"""Build the app icon and splash images from the AtLast logo (transparent PNG).

    python tool/make_brand_assets.py path/to/atlast_logo.png

Writes assets/icon/* and assets/splash/*, then run:
    dart run flutter_launcher_icons && dart run flutter_native_splash:create
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

NAVY_TOP, NAVY_BOTTOM = (22, 38, 84), (7, 13, 28)  # brand navy #0F1E3D, deepened to the app background
VIOLET, CYAN = (123, 92, 240), (26, 168, 240)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets")


def split_logo(path):
    """Returns (mark, wordmark) as RGBA crops of the logo."""
    im = Image.open(path).convert("RGBA")
    a = np.asarray(im)
    vis = a[..., 3] > 40
    rows = np.where(vis.any(1))[0]
    gap = np.where(np.diff(rows) > 5)[0][0]  # the space between mark and wordmark
    def crop(r0, r1):
        cols = np.where(vis[r0:r1 + 1].any(0))[0]
        return im.crop((cols[0], r0, cols[-1] + 1, r1 + 1))
    return crop(rows[0], rows[gap]), crop(rows[gap + 1], rows[-1])


def on_dark(img):
    """Navy parts of the logo become white; the violet/cyan sparkle keeps its colours."""
    a = np.asarray(img).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3:]
    sat = rgb.max(2) - rgb.min(2)
    navy = (sat < 90) | (rgb.max(2) < 120)
    rgb[navy] = 255
    return Image.fromarray(np.concatenate([rgb, al], 2).astype(np.uint8))


def silhouette(img, color=(255, 255, 255)):
    a = np.asarray(img).copy()
    a[..., :3] = color
    return Image.fromarray(a)


def background(size):
    y = np.linspace(0, 1, size)[:, None]
    x = np.linspace(0, 1, size)[None, :]
    t = np.clip(0.65 * y + 0.35 * x, 0, 1)[..., None]
    bg = np.array(NAVY_TOP) * (1 - t) + np.array(NAVY_BOTTOM) * t
    # Soft violet and cyan glows, echoing the sparkle.
    for (cx, cy, r, col, k) in [(0.72, 0.22, 0.42, VIOLET, 0.35), (0.25, 0.85, 0.5, CYAN, 0.22)]:
        d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / r
        g = (np.clip(1 - d, 0, 1) ** 2)[..., None] * k
        bg = bg * (1 - g) + np.array(col) * g
    return Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB")


def place(canvas, mark, width_frac, center=(0.5, 0.5), glow=True):
    w = int(canvas.width * width_frac)
    m = mark.resize((w, int(mark.height * w / mark.width)), Image.LANCZOS)
    x = int(canvas.width * center[0] - m.width / 2)
    y = int(canvas.height * center[1] - m.height / 2)
    if glow:
        pad = int(canvas.width * 0.08)  # room for the blur, so the glow has no hard edge
        halo = Image.new("RGBA", (m.width + 2 * pad, m.height + 2 * pad))
        halo.alpha_composite(silhouette(m, CYAN), (pad, pad))
        halo = halo.filter(ImageFilter.GaussianBlur(canvas.width * 0.025))
        halo.putalpha(halo.getchannel("A").point(lambda v: int(v * 0.45)))
        if canvas.mode == "RGBA":
            canvas.alpha_composite(halo, (x - pad, y - pad))
        else:
            canvas.paste(halo, (x - pad, y - pad), halo)
    if canvas.mode == "RGBA":
        canvas.alpha_composite(m, (x, y))
    else:
        canvas.paste(m, (x, y), m)
    return canvas


def main(logo):
    mark, word = split_logo(logo)
    mark_d, word_d = on_dark(mark), on_dark(word)
    os.makedirs(f"{OUT}/icon", exist_ok=True)
    os.makedirs(f"{OUT}/splash", exist_ok=True)

    # iOS / legacy Android icon: opaque, square (the OS rounds the corners).
    place(background(1024), mark_d, 0.56).save(f"{OUT}/icon/app_icon.png")
    # Android adaptive icon: background layer + foreground inside the 66% safe zone.
    background(1024).save(f"{OUT}/icon/adaptive_background.png")
    place(Image.new("RGBA", (1024, 1024)), mark_d, 0.40).save(f"{OUT}/icon/adaptive_foreground.png")
    # Android 13 themed icon: a single-colour silhouette.
    place(Image.new("RGBA", (1024, 1024)), silhouette(mark), 0.40, glow=False).save(f"{OUT}/icon/monochrome.png")
    # Splash: the mark (Android 12+ shows it inside a circle, so keep it small) + wordmark at the bottom.
    place(Image.new("RGBA", (1152, 1152)), mark_d, 0.42).save(f"{OUT}/splash/splash_android12.png")
    place(Image.new("RGBA", (768, 768)), mark_d, 0.62).save(f"{OUT}/splash/splash_logo.png")
    bw = word_d.resize((600, int(word_d.height * 600 / word_d.width)), Image.LANCZOS)
    branding = Image.new("RGBA", (800, bw.height + 40))
    branding.alpha_composite(bw, (100, 20))
    branding.save(f"{OUT}/splash/branding.png")
    # In-app header mark.
    mark_d.resize((256, int(mark_d.height * 256 / mark_d.width)), Image.LANCZOS).save(f"{OUT}/icon/mark_on_dark.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "atlast_logo.png"))
