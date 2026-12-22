"""Generate sample photos and videos (procedural scenes, no copyrighted media) for tests and demos.

    python -m tests.make_samples /tmp/samples
"""
from __future__ import annotations

import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def _sky(w, h, top, bottom):
    t = np.linspace(0, 1, h)[:, None, None]
    return (np.array(top)[None, None, :] * (1 - t) + np.array(bottom)[None, None, :] * t).repeat(w, axis=1)


def _ridge(rng, w, base, amp, rough):
    x = np.arange(w)
    y = np.full(w, float(base))
    for k in range(1, 6):
        y += amp / k * np.sin(x / w * np.pi * (k * rough) + rng.uniform(0, 6))
    return y


def landscape(path, w, h, seed, top, bottom, sun, layers, exposure=1.0, stars=False):
    rng = np.random.default_rng(seed)
    img = _sky(w, h, top, bottom)
    if stars:
        for _ in range(500):
            img[rng.integers(0, h // 2), rng.integers(0, w)] = 230
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    if sun:
        sx, sy, r, col = sun
        for g in range(6, 0, -1):
            d.ellipse([sx - r * g / 2, sy - r * g / 2, sx + r * g / 2, sy + r * g / 2], fill=col + (18,))
        d.ellipse([sx - r, sy - r, sx + r, sy + r], fill=col + (255,))
    for i, (base, amp, col) in enumerate(layers):
        ys = _ridge(rng, w, base * h, amp * h, 2 + i)
        d.polygon([(0, h)] + [(x, ys[x]) for x in range(0, w, 4)] + [(w, h)], fill=col)
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    arr = np.asarray(im, dtype=np.float32) * exposure + rng.normal(0, 2.5, (h, w, 3))
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(path, quality=92)


def city(path, w, h, seed, exposure=0.45):
    rng = np.random.default_rng(seed)
    im = Image.fromarray(_sky(w, h, (10, 12, 40), (60, 30, 90)).astype(np.uint8))
    d = ImageDraw.Draw(im)
    x = 0
    while x < w:
        bw, bh = rng.integers(w // 14, w // 7), rng.integers(h // 4, int(h * 0.75))
        d.rectangle([x, h - bh, x + bw, h], fill=(18, 20, 34))
        for wy in range(h - bh + 12, h - 10, 22):
            for wx in range(x + 8, x + bw - 10, 18):
                if rng.random() < 0.45:
                    c = (255, 210, 120) if rng.random() < 0.7 else (120, 200, 255)
                    d.rectangle([wx, wy, wx + 8, wy + 12], fill=c)
        x += bw + rng.integers(2, 10)
    arr = np.asarray(im, dtype=np.float32) * exposure + rng.normal(0, 3, (h, w, 3))
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(path, quality=92)


def video(path, src, seconds, size):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"{src}:s={size}:r=30",
                    "-f", "lavfi", "-i", "sine=frequency=330:sample_rate=44100", "-t", str(seconds),
                    "-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-c:a", "aac",
                    "-shortest", path], check=True)


def main(out: str) -> list[str]:
    os.makedirs(out, exist_ok=True)
    p = lambda n: os.path.join(out, n)  # noqa: E731
    landscape(p("01_sunset_lake.jpg"), 1600, 2000, 1, (40, 30, 110), (255, 150, 90), (800, 1150, 120, (255, 220, 150)),
              [(0.55, 0.05, (70, 40, 90)), (0.62, 0.04, (40, 25, 60)), (0.72, 0.02, (20, 15, 35))])
    landscape(p("02_sunset_lake_retake.jpg"), 1600, 2000, 1, (40, 30, 110), (255, 150, 90), (806, 1150, 120, (255, 220, 150)),
              [(0.55, 0.05, (70, 40, 90)), (0.62, 0.04, (40, 25, 60)), (0.72, 0.02, (20, 15, 35))], exposure=0.97)
    landscape(p("03_alps_morning.jpg"), 2400, 1600, 2, (90, 150, 230), (210, 230, 250), (1800, 350, 70, (255, 250, 220)),
              [(0.45, 0.12, (120, 130, 160)), (0.58, 0.08, (70, 100, 90)), (0.75, 0.04, (40, 70, 50))])
    city(p("04_city_night_dark.jpg"), 1440, 1920, 3)
    landscape(p("05_aurora.jpg"), 1500, 2000, 4, (5, 20, 30), (20, 120, 90), None,
              [(0.7, 0.04, (10, 25, 30)), (0.8, 0.02, (5, 12, 15))], stars=True)
    landscape(p("06_beach_noon.jpg"), 2000, 1500, 5, (60, 160, 240), (190, 230, 250), (300, 200, 60, (255, 255, 235)),
              [(0.62, 0.0, (30, 120, 170)), (0.8, 0.01, (235, 210, 160))], exposure=1.12)
    # A badly blurred shot the editor should skip or rank last.
    Image.open(p("03_alps_morning.jpg")).filter(ImageFilter.GaussianBlur(18)).save(p("07_blurry.jpg"), quality=85)

    video(p("08_clip_landscape.mp4"), "gradients=speed=0.03:c0=0x7B5CF0:c1=0x1AA8F0:c2=0xFF7A59:n=3", 9, "1920x1080")
    video(p("09_clip_portrait.mp4"), "mandelbrot=end_scale=0.02", 10, "1080x1920")
    video(p("10_clip_life.mp4"), "life=mold=10:life_color=#1AA8F0:death_color=#7B5CF0:ratio=0.2", 7, "1280x720")
    return sorted(os.path.join(out, f) for f in os.listdir(out))


if __name__ == "__main__":
    for f in main(sys.argv[1] if len(sys.argv) > 1 else "/tmp/samples"):
        print(f)
