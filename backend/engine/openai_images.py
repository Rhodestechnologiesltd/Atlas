"""OpenAI Image API (GPT Image models): text-to-image for look samples, and selfie edits for AI looks.

Key: OPENAI_API_KEY. Model: OPENAI_IMAGE_MODEL, otherwise the newest available of the names in MODELS
is used (the first that the account accepts is remembered).
"""
from __future__ import annotations

import base64
import io
import json
import os
import urllib.error
import urllib.request
import uuid

from PIL import Image

MODELS = [m for m in [os.environ.get("OPENAI_IMAGE_MODEL", "")] if m] + ["gpt-image-2", "gpt-image-1.5", "gpt-image-1"]
_working: list[str] = []


def key() -> str:
    return os.environ.get("OPENAI_API_KEY", "")


def _post(path: str, body: bytes, content_type: str) -> dict:
    req = urllib.request.Request(f"https://api.openai.com/v1/{path}", body,
                                 {"Authorization": f"Bearer {key()}", "Content-Type": content_type, "User-Agent": "AtLast-Studio/2.0 (+https://atlast.app)"})
    try:
        with urllib.request.urlopen(req, timeout=240) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")[:400]
        raise RuntimeError(f"OpenAI {e.code}: {detail}") from None


def _with_model(call):
    """Try the remembered model, else each name in turn until one is accepted."""
    names = _working[:1] or MODELS
    last = None
    for m in names:
        try:
            out = call(m)
            if not _working:
                _working.append(m)
            return out
        except RuntimeError as e:
            last = e
            msg = str(e).lower()
            if "model" in msg and ("not found" in msg or "does not exist" in msg or "invalid" in msg or "unsupported" in msg or "access" in msg):
                continue  # try the next model name
            raise
    raise last or RuntimeError("No image model available")


def _image(resp: dict) -> Image.Image:
    item = resp["data"][0]
    if item.get("b64_json"):
        return Image.open(io.BytesIO(base64.b64decode(item["b64_json"]))).convert("RGB")
    with urllib.request.urlopen(item["url"], timeout=60) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGB")


def generate(prompt: str, quality: str = "medium") -> Image.Image:
    def call(model: str):
        body = json.dumps({"model": model, "prompt": prompt, "size": "1024x1536", "quality": quality, "n": 1}).encode()
        return _image(_post("images/generations", body, "application/json"))

    return _with_model(call)


def edit(selfie: Image.Image, prompt: str, quality: str = "medium") -> Image.Image:
    buf = io.BytesIO()
    selfie.save(buf, "PNG")
    png = buf.getvalue()

    def call(model: str):
        b = uuid.uuid4().hex
        parts = []
        for name, value in (("model", model), ("prompt", prompt), ("size", "1024x1536"), ("quality", quality), ("n", "1")):
            parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())
        parts.append(f'--{b}\r\nContent-Disposition: form-data; name="image[]"; filename="selfie.png"\r\n'
                     f'Content-Type: image/png\r\n\r\n'.encode() + png + b"\r\n")
        parts.append(f"--{b}--\r\n".encode())
        return _image(_post("images/edits", b"".join(parts), f"multipart/form-data; boundary={b}"))

    return _with_model(call)
