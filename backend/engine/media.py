"""Ingest: work out what each upload is, its size, orientation, length and capture time."""
from __future__ import annotations

import json
import os
import subprocess
from dataclasses import dataclass, field
from datetime import datetime

from PIL import ExifTags, Image, ImageOps

try:  # iPhone HEIC photos
    from pillow_heif import register_heif_opener

    register_heif_opener()
except Exception:  # noqa: BLE001
    pass

PHOTO_EXT = {".jpg", ".jpeg", ".png", ".webp", ".heic", ".heif", ".bmp", ".tif", ".tiff"}
VIDEO_EXT = {".mp4", ".mov", ".m4v", ".webm", ".mkv", ".avi", ".3gp"}
AUDIO_EXT = {".mp3", ".m4a", ".aac", ".wav", ".ogg", ".flac"}


class MediaError(Exception):
    pass


@dataclass
class MediaItem:
    path: str
    name: str
    kind: str  # photo | video
    width: int
    height: int
    duration: float = 0.0  # seconds, videos only
    taken_at: float | None = None  # unix time if the file says when it was shot
    order: int = 0  # upload order, the fallback for chronology
    has_audio: bool = False
    hdr: bool = False  # HLG / PQ video (iPhone HDR)
    # Filled by analysis
    score: float = 0.0
    stats: dict = field(default_factory=dict)
    dropped: str | None = None  # reason it was left out

    @property
    def aspect(self) -> float:
        return self.width / max(self.height, 1)


def run(cmd: list[str], *, capture: bool = True, input_bytes: bytes | None = None, timeout: float = 600) -> bytes:
    proc = subprocess.run(cmd, input=input_bytes, stdout=subprocess.PIPE if capture else subprocess.DEVNULL,
                          stderr=subprocess.PIPE, timeout=timeout)
    if proc.returncode != 0:
        raise MediaError(f"{os.path.basename(cmd[0])} failed: {proc.stderr.decode(errors='ignore')[-600:]}")
    return proc.stdout if capture else b""


def ffprobe(path: str) -> dict:
    out = run(["ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", path])
    return json.loads(out)


def _parse_time(value: str | None) -> float | None:
    if not value:
        return None
    for fmt in ("%Y-%m-%dT%H:%M:%S.%fZ", "%Y-%m-%dT%H:%M:%SZ", "%Y-%m-%dT%H:%M:%S%z", "%Y:%m:%d %H:%M:%S",
                "%Y-%m-%d %H:%M:%S"):
        try:
            return datetime.strptime(value.strip(), fmt).timestamp()
        except ValueError:
            continue
    return None


def load_item(path: str, name: str, order: int) -> MediaItem:
    ext = os.path.splitext(name)[1].lower()
    if ext in PHOTO_EXT:
        return _load_photo(path, name, order)
    if ext in VIDEO_EXT:
        return _load_video(path, name, order)
    # Unknown extension: let ffprobe decide.
    try:
        return _load_video(path, name, order)
    except MediaError:
        return _load_photo(path, name, order)


def _load_photo(path: str, name: str, order: int) -> MediaItem:
    try:
        with Image.open(path) as im:
            exif = im.getexif()
            taken = None
            if exif:
                sub = exif.get_ifd(ExifTags.IFD.Exif) if hasattr(ExifTags, "IFD") else {}
                taken = _parse_time(sub.get(36867) or exif.get(306))  # DateTimeOriginal / DateTime
            im = ImageOps.exif_transpose(im)
            w, h = im.size
    except Exception as exc:  # noqa: BLE001
        raise MediaError(f"{name}: not a readable image") from exc
    return MediaItem(path, name, "photo", w, h, taken_at=taken, order=order)


def _load_video(path: str, name: str, order: int) -> MediaItem:
    info = ffprobe(path)
    v = next((s for s in info.get("streams", []) if s.get("codec_type") == "video"), None)
    if v is None:
        raise MediaError(f"{name}: no video stream")
    w, h = int(v["width"]), int(v["height"])
    rot = 0
    for sd in v.get("side_data_list", []) or []:
        if "rotation" in sd:
            rot = int(float(sd["rotation"]))
    rot = int((v.get("tags") or {}).get("rotate", rot))
    if abs(rot) % 180 == 90:  # phone videos shot upright are stored sideways + a rotation flag
        w, h = h, w
    dur = float(info.get("format", {}).get("duration") or v.get("duration") or 0)
    if dur <= 0.3:
        raise MediaError(f"{name}: video too short")
    tags = {**(info.get("format", {}).get("tags") or {}), **(v.get("tags") or {})}
    taken = _parse_time(tags.get("com.apple.quicktime.creationdate") or tags.get("creation_time"))
    has_audio = any(s.get("codec_type") == "audio" for s in info.get("streams", []))
    hdr = v.get("color_transfer") in ("arib-std-b67", "smpte2084")
    return MediaItem(path, name, "video", w, h, duration=dur, taken_at=taken, order=order, has_audio=has_audio,
                     hdr=hdr)
