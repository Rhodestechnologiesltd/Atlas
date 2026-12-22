"""AI looks generation.

Provider is chosen by environment (AI_PROVIDER=selfhost|openai|replicate|local forces one):
  SELFHOST_URL set        -> our own GPU worker (gpu-worker/, open model Qwen-Image-Edit-2511, Apache 2.0):
                             no per-picture fee; see gpu-worker/README.md
  REPLICATE_API_TOKEN set -> Replicate (default model google/nano-banana-2.1, which keeps the person's
                             likeness best). Override with REPLICATE_MODEL (FLUX Kontext models also work).
  otherwise               -> the local stylizer (stylize.py): instant, offline, simpler results.
"""
from __future__ import annotations

import base64
import io
import json
import os
import time
import urllib.error
import urllib.request
from typing import Callable

from PIL import Image

from . import stylize
from .looks import Look

REPLICATE_TOKEN = os.environ.get("REPLICATE_API_TOKEN", "")
REPLICATE_MODEL = os.environ.get("REPLICATE_MODEL", "google/nano-banana-2.1")

_WHO = {"men": ("man", "his"), "women": ("woman", "her"), "kids": ("child", "their")}


def identity_prompt(look: Look, k: int = 0) -> str:
    """An edit instruction that keeps the exact person. Image models redraw the face when asked to
    "transform" someone, so the wording asks to keep the person and change only the scene and style."""
    noun, pos = _WHO.get(look.group, ("person", "their"))
    variation = ["", " Use a slightly different pose and camera angle.", " Use a different framing, slightly closer.",
                 " Use a different moment and expression that still looks natural for this person."][k % 4]
    kids = " Wholesome and age-appropriate." if look.group == "kids" else ""
    return (f"Create a portrait of the exact same {noun} from the reference photo as {look.scene}. "
            f"This must be unmistakably the same real individual: keep {pos} exact face shape, eyes, eyebrows, "
            f"nose, lips, ears, jawline, beard or facial hair, hairline, hair texture, skin tone, age and body build. "
            f"Do not beautify, slim, de-age or replace the face; keep any glasses, piercings or marks. "
            f"Change only the clothing, setting, lighting and art style to match the theme, and keep the face "
            f"clearly visible and recognisable even in a stylised look.{kids}{variation} Head-and-shoulders, high detail.")


SELFHOST_URL = os.environ.get("SELFHOST_URL", "").rstrip("/")
SELFHOST_TOKEN = os.environ.get("SELFHOST_TOKEN", "")


def provider() -> str:
    from . import openai_images

    forced = os.environ.get("AI_PROVIDER", "").strip().lower()
    if forced in ("selfhost", "openai", "replicate", "local"):
        return forced
    if SELFHOST_URL:
        return "selfhost"
    if openai_images.key():
        return "openai"
    return "replicate" if REPLICATE_TOKEN else "local"


def _selfhost_one(look: Look, selfie: Image.Image, k: int,
                  on_wait: Callable[[float], None] | None = None) -> Image.Image:
    """Our own GPU worker: POST {image, prompt, seed} -> {image}. A cold worker answers 503 while it
    loads the model; we wait and try again."""
    buf = io.BytesIO()
    selfie.save(buf, "JPEG", quality=92)
    body = json.dumps({"image": base64.b64encode(buf.getvalue()).decode(), "prompt": identity_prompt(look, k),
                       "seed": 1000 + k * 7919, "width": 768, "height": 1024}).encode()
    headers = {"Content-Type": "application/json", "User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"}
    if SELFHOST_TOKEN:
        headers["Authorization"] = f"Bearer {SELFHOST_TOKEN}"
    deadline = time.time() + 420
    while True:
        try:
            req = urllib.request.Request(SELFHOST_URL + "/edit", body, headers, method="POST")
            with urllib.request.urlopen(req, timeout=300) as r:
                out = json.loads(r.read())
            return Image.open(io.BytesIO(base64.b64decode(out["image"]))).convert("RGB")
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or time.time() > deadline:
                raise RuntimeError(f"The AI worker said {e.code}. Please try again.") from None
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if time.time() > deadline:
                raise RuntimeError("The AI worker is not reachable right now. Please try again.") from None
        if on_wait:
            on_wait(10.0)
        time.sleep(10)


def _req(url: str, data: dict | None = None, wait: bool = False,
         on_wait: Callable[[float], None] | None = None) -> dict:
    """Call Replicate. On 429 (low-credit accounts get ~6 new pictures a minute) wait and try again."""
    for _ in range(30):
        try:
            return _req_once(url, data, wait)
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            try:
                pause = float(json.loads(e.read().decode("utf-8", "replace")).get("retry_after", 10))
            except Exception:  # noqa: BLE001
                pause = 10.0
            pause = min(max(pause, 1.0), 60.0) + 1.0
            if on_wait:
                on_wait(pause)
            time.sleep(pause)
    raise RuntimeError("The AI is busy right now. Please try again in a minute.")


def _req_once(url: str, data: dict | None = None, wait: bool = False) -> dict:
    headers = {"Authorization": f"Bearer {REPLICATE_TOKEN}", "Content-Type": "application/json",
               "User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"}
    if wait:
        headers["Prefer"] = "wait=60"
    body = json.dumps(data).encode() if data is not None else None
    with urllib.request.urlopen(urllib.request.Request(url, body, headers, method="POST" if body else "GET"),
                                timeout=120) as r:
        return json.loads(r.read())


def _replicate_one(look: Look, selfie: Image.Image, seed: int,
                   on_wait: Callable[[float], None] | None = None) -> Image.Image:
    buf = io.BytesIO()
    selfie.save(buf, "JPEG", quality=88)
    data_uri = "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()
    k = (seed - 1000) // 7919
    prompt = identity_prompt(look, k)
    if "kontext" in REPLICATE_MODEL:
        inp = {"prompt": prompt, "input_image": data_uri, "aspect_ratio": "3:4", "output_format": "jpg",
               "seed": seed, "safety_tolerance": 2}
    else:  # Nano Banana family (and most newer edit models)
        inp = {"prompt": prompt, "image_input": [data_uri], "aspect_ratio": "3:4", "output_format": "jpg"}
        if "nano-banana-2" in REPLICATE_MODEL:
            inp["resolution"] = "1K"
    pred = _req(f"https://api.replicate.com/v1/models/{REPLICATE_MODEL}/predictions", {"input": inp},
                wait=True, on_wait=on_wait)
    deadline = time.time() + 180
    while pred.get("status") not in ("succeeded", "failed", "canceled"):
        if time.time() > deadline:
            raise RuntimeError("The AI took too long. Please try again.")
        time.sleep(1.5)
        pred = _req(pred["urls"]["get"], on_wait=on_wait)
    if pred["status"] != "succeeded":
        raise RuntimeError(pred.get("error") or "The AI could not make this look. Try another photo.")
    out = pred["output"]
    url = out[0] if isinstance(out, list) else out
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"}), timeout=60) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGB")


def generate(look: Look, selfie_path: str, count: int, out_dir: str,
             progress: Callable[[float, str], None]) -> list[str]:
    os.makedirs(out_dir, exist_ok=True)
    progress(0.05, "Reading your selfie")
    selfie = stylize.prepare(selfie_path)
    selfie.save(os.path.join(out_dir, "selfie.jpg"), quality=88)
    paths: list[str] = []
    mask = None
    for k in range(count):
        frac = 0.1 + 0.85 * k / count
        progress(frac, f"Brewing version {k + 1} of {count}")
        try:
            if provider() == "openai":
                from . import openai_images

                img = openai_images.edit(selfie, look.prompt + (f" Variation {k + 1}." if count > 1 else ""))
            elif provider() == "selfhost":
                img = _selfhost_one(look, selfie, k,
                                    on_wait=lambda s, f=frac, n=k: progress(f, f"Waking the AI ({n + 1} of {count})"))
            elif provider() == "replicate":
                img = _replicate_one(look, selfie, seed=1000 + k * 7919,
                                     on_wait=lambda s, f=frac, n=k: progress(f, f"Waiting for the AI ({n + 1} of {count})"))
            else:
                img = None
        except Exception:
            if paths:  # keep the versions already made rather than losing them all
                break
            raise
        if img is None:
            if mask is None and look.effect not in ("noir", "film70", "popart"):
                progress(0.12, "Finding you in the photo")
                mask = stylize.person_mask(selfie)
            img = stylize.apply(look.effect, selfie, variant=k, mask=mask)
        p = os.path.join(out_dir, f"{k}.jpg")
        img.save(p, quality=90)
        paths.append(p)
    progress(1.0, "Fresh from the cauldron")
    return paths
