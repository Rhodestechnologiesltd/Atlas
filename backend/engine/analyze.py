"""Analysis: score every photo and every moment of every video, find duplicates,
and work out a colour/light correction ("grade") for each shot.

All measurements run on small copies (~320 px), so a 60-item upload analyses in seconds.
"""
from __future__ import annotations

from dataclasses import dataclass

import os

import numpy as np
from PIL import Image, ImageOps

from .color import open_srgb, sdr_chain
from .media import MediaItem, run

SMALL = 320


@dataclass
class Grade:
    """Correction applied to a shot. Neutral = gamma 1, contrast 1, saturation 1, gains 1."""
    gamma: float = 1.0  # >1 brightens (out = in ** (1 / gamma))
    contrast: float = 1.0
    saturation: float = 1.0
    gains: tuple[float, float, float] = (1.0, 1.0, 1.0)
    light: str = "day"  # night | golden | morning | day: how the shot was lit
    denoise: float = 0.0  # 0..1, used for night shots
    lift: float = 0.0  # raised blacks (film look), 0..0.1

    @property
    def is_noticeable(self) -> bool:
        return (abs(self.gamma - 1) > 0.06 or abs(self.contrast - 1) > 0.05
                or max(abs(g - 1) for g in self.gains) > 0.04)

    @property
    def brightened(self) -> bool:
        return self.gamma > 1.08

    def ffmpeg_filter(self) -> str:
        r, g, b = self.gains
        f = []
        if self.denoise > 0.05:
            k = 2 + 4 * self.denoise
            f.append(f"hqdn3d={k:.1f}:{k * 0.75:.1f}:{k * 1.5:.1f}:{k * 1.1:.1f}")
        f.append(f"colorchannelmixer=rr={r:.3f}:gg={g:.3f}:bb={b:.3f}")
        f.append(f"eq=gamma={self.gamma:.3f}:contrast={self.contrast:.3f}:saturation={self.saturation:.3f}")
        if self.lift > 0.005:
            f.append(f"colorlevels=romin={self.lift:.3f}:gomin={self.lift:.3f}:bomin={self.lift:.3f}")
        return ",".join(f)

    def apply(self, rgb: np.ndarray) -> np.ndarray:
        """Same correction in numpy (float32 0..1), used for photos."""
        a = rgb * np.array(self.gains, dtype=np.float32)
        a = np.clip(a, 0, 1) ** (1 / self.gamma)
        a = (a - 0.5) * self.contrast + 0.5
        luma = (0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2])[..., None]
        a = luma + (a - luma) * self.saturation
        a = np.clip(a, 0, 1)
        if self.lift > 0.005:
            a = self.lift + a * (1 - self.lift)
        return a


# ---------------------------------------------------------------- frame metrics

def _luma(rgb: np.ndarray) -> np.ndarray:
    return 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]


def sharpness(gray: np.ndarray) -> float:
    """Variance of the Laplacian: blurry frames score low."""
    lap = (-4 * gray[1:-1, 1:-1] + gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:])
    return float(lap.var())


def colorfulness(rgb: np.ndarray) -> float:
    """Hasler & Suesstrunk colourfulness, on 0..1 input."""
    rg = rgb[..., 0] - rgb[..., 1]
    yb = 0.5 * (rgb[..., 0] + rgb[..., 1]) - rgb[..., 2]
    return float(np.hypot(rg.std(), yb.std()) + 0.3 * np.hypot(rg.mean(), yb.mean()))


def exposure_quality(gray: np.ndarray) -> float:
    """1.0 for a well-exposed frame, falling towards 0 for very dark, blown-out or flat ones."""
    mean = float(gray.mean())
    clipped = float(((gray < 0.02) | (gray > 0.98)).mean())
    spread = float(np.percentile(gray, 95) - np.percentile(gray, 5))
    q = 1 - min(abs(mean - 0.47) / 0.47, 1) * 0.7 - clipped * 0.8 + min(spread / 0.6, 1) * 0.3 - 0.3
    return float(np.clip(q, 0, 1))


def frame_score(rgb: np.ndarray) -> tuple[float, dict]:
    gray = _luma(rgb)
    s = sharpness(gray)
    c = colorfulness(rgb)
    e = exposure_quality(gray)
    stats = {"sharp": s, "color": c, "exposure": e, "mean": float(gray.mean())}
    # Sharpness on a log scale that saturates: past "clearly in focus", more edges add nothing.
    sharp_q = float(np.clip((np.log10(max(s, 1e-7)) + 5) / 2.5, 0, 1))
    stats["sharp_q"] = sharp_q
    score = 0.45 * sharp_q + 0.3 * e + 0.25 * min(c / 0.35, 1)
    return float(score), stats


def dhash(gray: np.ndarray) -> int:
    """64-bit difference hash for near-duplicate detection."""
    small = np.asarray(Image.fromarray((gray * 255).astype(np.uint8)).resize((9, 8), Image.BILINEAR), dtype=np.int16)
    bits = (small[:, 1:] > small[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


def hamming(a: int, b: int) -> int:
    return bin(a ^ b).count("1")


def classify_light(rgb: np.ndarray, hour: int | None = None) -> str:
    """How the shot was lit, from its pixels and (when the file says) the hour it was taken."""
    gray = _luma(rgb)
    mean = float(gray.mean())
    r, g, b = rgb.reshape(-1, 3).mean(axis=0)
    warmth = float((r - b) / max(r + b, 1e-3))  # > 0 = warm cast
    night_hours = hour is not None and (hour >= 20 or hour < 5)
    if mean < 0.17 or (night_hours and mean < 0.33):
        return "night"
    if (warmth > 0.10 and mean < 0.55) or (hour is not None and 16 <= hour < 20 and warmth > 0.03):
        return "golden"
    if hour is not None and 5 <= hour < 10:
        return "morning"
    return "day"


# Per lighting: target brightness, how far to move toward it, how much of the colour cast to remove,
# saturation, contrast, and noise clean-up. Night is lifted most and cleaned; golden hour keeps its warmth.
LIGHT_PROFILES = {
    "night": dict(target=0.36, move=0.75, wb=0.25, sat=1.08, contrast=1.04, denoise=0.6),
    "golden": dict(target=0.42, move=0.5, wb=0.12, sat=1.10, contrast=1.05, denoise=0.0),
    "morning": dict(target=0.48, move=0.6, wb=0.35, sat=1.06, contrast=1.06, denoise=0.0),
    "day": dict(target=0.47, move=0.65, wb=0.5, sat=1.08, contrast=None, denoise=0.0),
}


def grade_for(rgb: np.ndarray, hour: int | None = None) -> Grade:
    """Auto exposure, contrast and white balance, tuned to the time of day. Gentle by design."""
    light = classify_light(rgb, hour)
    p = LIGHT_PROFILES[light]
    gray = _luma(rgb)
    mean = float(np.clip(gray.mean(), 0.03, 0.97))
    gamma = float(np.clip(np.log(mean) / np.log(p["target"]), 0.8, 1.7))
    gamma = 1 + (gamma - 1) * p["move"]
    p5, p95 = np.percentile(gray, [5, 95])
    contrast = p["contrast"] or float(np.clip(0.78 / max(p95 - p5, 0.1), 0.95, 1.18))
    means = rgb.reshape(-1, 3).mean(axis=0)
    gains = means.mean() / np.maximum(means, 1e-3)
    gains = np.clip(1 + (gains - 1) * p["wb"], 0.85, 1.18)
    sat = float(np.clip(p["sat"] + 0.04 - colorfulness(rgb) * 0.25, 1.0, 1.15))
    return Grade(round(gamma, 3), round(contrast, 3), round(sat, 3), tuple(round(float(x), 3) for x in gains),
                 light=light, denoise=p["denoise"])


def interest_center(gray: np.ndarray) -> tuple[float, float]:
    """Where the detail is (0..1, 0..1): used to aim the 9:16 crop at the subject, not the middle."""
    gy, gx = np.gradient(gray)
    energy = np.hypot(gx, gy)
    energy = energy - energy.mean() * 0.5
    energy[energy < 0] = 0
    total = energy.sum()
    if total <= 1e-6:
        return 0.5, 0.5
    h, w = energy.shape
    cx = float((energy.sum(axis=0) * np.arange(w)).sum() / total / w)
    cy = float((energy.sum(axis=1) * np.arange(h)).sum() / total / h)
    # Lean back toward the centre: the energy centroid is a hint, not a certainty.
    return 0.5 + (cx - 0.5) * 0.7, 0.5 + (cy - 0.5) * 0.7


# ---------------------------------------------------------------- photos

def _hour(item: MediaItem) -> int | None:
    from datetime import datetime

    return datetime.fromtimestamp(item.taken_at).hour if item.taken_at else None


import threading

_FACE = None
_YUNET = None
_FACE_LOCK = threading.Lock()  # the detectors keep per-call state: one image at a time
_CV = os.path.join(os.path.dirname(__file__), "..", "assets", "cv")


def _detect(rgb8: np.ndarray):
    """Face boxes (x, y, w, h) in pixels. YuNet (a small neural detector bundled in assets/cv)
    when available, otherwise OpenCV's Haar cascade. Empty list when OpenCV is missing."""
    global _FACE, _YUNET
    try:
        import cv2  # optional: opencv-python-headless
    except ImportError:
        return []
    h, w = rgb8.shape[:2]
    bgr = cv2.cvtColor(rgb8, cv2.COLOR_RGB2BGR)
    model = os.path.join(_CV, "face_detection_yunet_2023mar.onnx")
    if hasattr(cv2, "FaceDetectorYN") and os.path.exists(model):
        if _YUNET is None:
            _YUNET = cv2.FaceDetectorYN.create(model, "", (w, h), 0.75, 0.3, 50)
        _YUNET.setInputSize((w, h))
        _, found = _YUNET.detect(bgr)
        return [] if found is None else [tuple(float(v) for v in f[:4]) for f in found]
    if _FACE is None:
        local = os.path.join(_CV, "haarcascade_frontalface_default.xml")
        bundled = os.path.join(getattr(getattr(cv2, "data", None), "haarcascades", ""), "haarcascade_frontalface_default.xml")
        _FACE = cv2.CascadeClassifier(local if os.path.exists(local) else bundled)
    if _FACE.empty():
        return []
    gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
    found = _FACE.detectMultiScale(gray, scaleFactor=1.1, minNeighbors=7, minSize=(max(20, w // 25), max(20, w // 25)))
    return [tuple(float(v) for v in f) for f in found]


def face_center(rgb8: np.ndarray) -> tuple[float, float, int] | None:
    """Centre of the faces in a photo (0..1) and how many. None when no face is found.
    Also sets face_center.last_main (centre of the biggest face) and .last_size (its width, 0..1)."""
    try:
        with _FACE_LOCK:
            faces = _detect(rgb8)
    except Exception:  # noqa: BLE001 - face finding only improves framing; never fail the photo
        return None
    if not faces:
        return None
    h, w = rgb8.shape[:2]
    biggest = max(f[2] * f[3] for f in faces)
    faces = [f for f in faces if f[2] * f[3] >= biggest * 0.35]  # drop small or distant hits
    area = sum(fw * fh for _, _, fw, fh in faces)
    cx = sum((x + fw / 2) * fw * fh for x, _, fw, fh in faces) / area / w
    cy = sum((y + fh / 2) * fw * fh for _, y, fw, fh in faces) / area / h
    big = max(faces, key=lambda f: f[2] * f[3])
    face_center.last_size = big[2] / w
    face_center.last_main = ((big[0] + big[2] / 2) / w, (big[1] + big[3] / 2) / h)
    return float(cx), float(cy), len(faces)


def analyze_photo(item: MediaItem) -> None:
    im = open_srgb(item.path)
    big = im.copy()
    big.thumbnail((640, 640))
    im.thumbnail((SMALL, SMALL))
    rgb = np.asarray(im, dtype=np.float32) / 255
    score, stats = frame_score(rgb)
    gray = _luma(rgb)
    item.score = score
    center = interest_center(gray)
    faces = face_center(np.asarray(big.convert("RGB")))
    if faces:  # keep people in frame when the photo is cropped to 9:16, 4:5, 1:1 or 16:9
        center = (0.15 * center[0] + 0.85 * faces[0], 0.15 * center[1] + 0.85 * min(faces[1] + 0.08, 0.9))
    item.stats = {**stats, "hash": dhash(gray), "center": center, "faces": faces[2] if faces else 0,
                  "grade": grade_for(rgb, _hour(item))}


# ---------------------------------------------------------------- videos

def sample_video(item: MediaItem, max_samples: int = 90) -> tuple[np.ndarray, np.ndarray]:
    """Decode evenly spaced small frames. Returns (times, frames[N,H,W,3] float32)."""
    fps = min(4.0, max_samples / max(item.duration, 0.5))
    w = 160
    h = int(round(w / item.aspect / 2) * 2) or 90
    raw = run(["ffmpeg", "-v", "error", "-i", item.path, "-an", "-vf",
               f"fps={fps:.4f},{sdr_chain(item.hdr, item.height)}scale={w}:{h}",
               "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], timeout=300)
    n = len(raw) // (w * h * 3)
    if n == 0:
        raise ValueError(f"{item.name}: could not decode frames")
    frames = np.frombuffer(raw[: n * w * h * 3], dtype=np.uint8).reshape(n, h, w, 3).astype(np.float32) / 255
    times = (np.arange(n) + 0.5) / fps
    return times, frames


def analyze_video(item: MediaItem) -> None:
    times, frames = sample_video(item)
    scores, motion = [], []
    prev = None
    for f in frames:
        s, _ = frame_score(f)
        scores.append(s)
        g = _luma(f)
        motion.append(0.0 if prev is None else float(np.abs(g - prev).mean()))
        prev = g
    scores = np.array(scores)
    motion = np.array(motion)
    if len(motion) > 1:
        motion[0] = motion[1]
    # Hard cuts inside the clip: a jump far above the clip's usual motion.
    cut = motion > max(0.12, float(np.median(motion)) * 5)
    # Some motion makes a shot lively; shaky chaos does not.
    liveliness = np.clip(motion / 0.04, 0, 1) - np.clip((motion - 0.09) / 0.1, 0, 1)
    moment = 0.75 * scores + 0.25 * liveliness
    mid = frames[len(frames) // 2]
    item.score = float(np.percentile(moment, 80))
    item.stats = {
        "times": times, "moment": moment, "cut": cut,
        "grade": grade_for(frames[len(frames) // 4: max(len(frames) * 3 // 4, len(frames) // 4 + 1)].mean(axis=0),
                           _hour(item)),
        "center": interest_center(_luma(mid)), "hash": dhash(_luma(mid)),
        "motion": float(motion.mean()),
    }


def best_windows(item: MediaItem, length: float, count: int, avoid: list[tuple[float, float]] | None = None
                 ) -> list[tuple[float, float]]:
    """The `count` best non-overlapping [start, end) windows of `length` seconds in a video,
    never spanning one of the clip's own hard cuts."""
    times, moment, cut = item.stats["times"], item.stats["moment"], item.stats["cut"]
    length = min(length, item.duration - 0.1)
    if length <= 0:
        return []
    taken = list(avoid or [])
    out: list[tuple[float, float]] = []
    step = max(0.25, length / 6)
    starts = np.arange(0.0, max(item.duration - length, 0) + 1e-6, step)
    candidates = []
    for s in starts:
        e = s + length
        inside = (times >= s) & (times < e)
        if not inside.any():
            continue
        if cut[inside][1:].any():  # a cut after the first sample = two shots glued together
            continue
        # Skip the first half-second of a clip (shaky start) where possible.
        penalty = 0.08 if s < 0.4 and item.duration > length + 1 else 0
        candidates.append((float(moment[inside].mean()) - penalty, float(s), float(e)))
    candidates.sort(reverse=True)
    for _, s, e in candidates:
        if all(e <= a or s >= b for a, b in taken):
            out.append((s, e))
            taken.append((s, e))
            if len(out) == count:
                break
    if not out:
        out = [(0.0, length)]
    return sorted(out)
