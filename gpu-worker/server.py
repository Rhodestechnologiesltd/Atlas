"""AtLast GPU worker: our own AI portrait engine, so portraits need no third-party AI service.

Runs the open model Qwen-Image-Edit-2511 (Apache 2.0, commercial use allowed) on one NVIDIA GPU.

    POST /edit   {"image": <base64 JPEG/PNG>, "prompt": str, "seed": int, "width": int, "height": int}
              -> {"image": <base64 JPEG>, "seconds": float}
    GET  /health -> {"ready": bool}

While the model is still loading, /edit answers 503 and the studio waits and retries.
Set WORKER_TOKEN and send "Authorization: Bearer <token>" (the studio's SELFHOST_TOKEN).
"""
from __future__ import annotations

import base64
import hmac
import io
import os
import threading
import time

from fastapi import FastAPI, Header, HTTPException
from PIL import Image
from pydantic import BaseModel

MODEL = os.environ.get("MODEL_ID", "Qwen/Qwen-Image-Edit-2511")
STEPS = int(os.environ.get("STEPS", 40))
TOKEN = os.environ.get("WORKER_TOKEN", "")
OFFLOAD = os.environ.get("CPU_OFFLOAD", "0") == "1"  # for 24-40 GB cards: slower, fits

app = FastAPI(title="AtLast GPU worker")
_pipe = None
_error: str | None = None
_gpu = threading.Lock()  # one picture at a time per GPU


def _load() -> None:
    global _pipe, _error
    try:
        import torch
        from diffusers import QwenImageEditPlusPipeline

        pipe = QwenImageEditPlusPipeline.from_pretrained(MODEL, torch_dtype=torch.bfloat16)
        if OFFLOAD:
            pipe.enable_model_cpu_offload()
        else:
            pipe.to("cuda")
        pipe.set_progress_bar_config(disable=True)
        _pipe = pipe
    except Exception as e:  # noqa: BLE001
        _error = f"{type(e).__name__}: {e}"
        raise


threading.Thread(target=_load, daemon=True).start()


class EditRequest(BaseModel):
    image: str
    prompt: str
    seed: int = 0
    width: int = 768
    height: int = 1024


@app.get("/health")
def health():
    return {"ready": _pipe is not None, "model": MODEL, "error": _error}


@app.post("/edit")
def edit(req: EditRequest, authorization: str | None = Header(None)):
    if TOKEN and not (authorization and hmac.compare_digest(authorization, f"Bearer {TOKEN}")):
        raise HTTPException(401, "Bad token")
    if _pipe is None:
        raise HTTPException(503, _error or "Model is loading")
    import torch

    try:
        src = Image.open(io.BytesIO(base64.b64decode(req.image))).convert("RGB")
    except Exception as e:  # noqa: BLE001
        raise HTTPException(400, "image must be a base64 JPEG or PNG") from e
    w, h = (max(256, min(1536, v)) // 16 * 16 for v in (req.width, req.height))
    t0 = time.time()
    with _gpu:
        out = _pipe(image=[src], prompt=req.prompt, negative_prompt=" ", true_cfg_scale=4.0, guidance_scale=1.0,
                    num_inference_steps=STEPS, width=w, height=h, num_images_per_prompt=1,
                    generator=torch.Generator(device="cpu").manual_seed(req.seed)).images[0]
    buf = io.BytesIO()
    out.convert("RGB").save(buf, "JPEG", quality=92)
    return {"image": base64.b64encode(buf.getvalue()).decode(), "seconds": round(time.time() - t0, 1)}
