"""Local AI-look effects: used when no image model is configured, and for instant previews.

The person is cut out (rembg if installed, otherwise OpenCV GrabCut around the detected face),
then placed into a drawn scene with matching light. Output is a 768x1024 JPEG."""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

W, H = 768, 1024
_SESSION = None


def _rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def prepare(path: str) -> Image.Image:
    """Open the selfie upright and crop it to 3:4 around the face."""
    im = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    im.thumbnail((1600, 1600))
    cx, cy, fw = 0.5, 0.4, 0.0
    try:
        from .analyze import face_center

        f = face_center(np.asarray(im))
        if f:
            (cx, cy), fw = face_center.last_main, face_center.last_size
    except Exception:  # noqa: BLE001
        pass
    w, h = im.size
    cw = min(w, h * 3 / 4)
    if fw:  # head and shoulders: the face about a third of the width
        cw = min(cw, max(fw * w * 3.0, w * 0.3))
    ch = cw * 4 / 3
    x0 = min(max(cx * w - cw / 2, 0), w - cw)
    y0 = min(max(cy * h - ch * 0.38, 0), h - ch)
    return im.crop((int(x0), int(y0), int(x0 + cw), int(y0 + ch))).resize((W, H), Image.LANCZOS)


def person_mask(im: Image.Image) -> np.ndarray:
    """0..1 mask of the person."""
    global _SESSION
    try:
        from rembg import new_session, remove

        if _SESSION is None:
            _SESSION = new_session("isnet-general-use")
        return np.asarray(remove(im, session=_SESSION, only_mask=True)).astype(np.float32) / 255
    except Exception:  # noqa: BLE001 - rembg is optional
        pass
    import cv2

    a = np.asarray(im)
    mask = np.zeros(a.shape[:2], np.uint8)
    rect = (int(W * 0.08), int(H * 0.04), int(W * 0.84), int(H * 0.95))
    bgd, fgd = np.zeros((1, 65), np.float64), np.zeros((1, 65), np.float64)
    cv2.grabCut(cv2.cvtColor(a, cv2.COLOR_RGB2BGR), mask, rect, bgd, fgd, 4, cv2.GC_INIT_WITH_RECT)
    m = np.where((mask == 1) | (mask == 3), 1.0, 0.0).astype(np.float32)
    return cv2.GaussianBlur(m, (0, 0), 2)


# ------------------------------------------------------------- backgrounds

def _vgrad(top, bottom) -> np.ndarray:
    t = np.linspace(0, 1, H)[:, None, None]
    return (np.array(top, np.float32) * (1 - t) + np.array(bottom, np.float32) * t) * np.ones((1, W, 1), np.float32)


def _glow(bg: np.ndarray, x, y, r, color, k=1.0) -> np.ndarray:
    Y, X = np.ogrid[:H, :W]
    g = np.exp(-((X - x) ** 2 + (Y - y) ** 2) / (2 * r * r))[..., None]
    return bg + g * np.array(color, np.float32) * k


def _dots(bg: np.ndarray, n, color, rmin, rmax, seed, alpha=1.0, blur=0) -> np.ndarray:
    im = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    rng = _rng(seed)
    for _ in range(n):
        x, y, r = rng.uniform(0, W), rng.uniform(0, H), rng.uniform(rmin, rmax)
        c = color if isinstance(color[0], int) else color[rng.integers(len(color))]
        d.ellipse((x - r, y - r, x + r, y + r), fill=(*c, int(255 * alpha * rng.uniform(0.5, 1))))
    if blur:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    im = im.convert("RGBA")
    im.alpha_composite(layer)
    return np.asarray(im.convert("RGB")).astype(np.float32)


def _city(seed=1) -> np.ndarray:
    img = Image.fromarray(np.clip(_vgrad((20, 4, 45), (70, 10, 80)), 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    rng = _rng(seed)
    for _ in range(36):
        x, bw, bh = rng.uniform(-30, W), rng.uniform(40, 110), rng.uniform(260, 820)
        d.rectangle((x, H - bh, x + bw, H), fill=(12, 14, 34))
        for yy in np.arange(H - bh + 12, H, 26):
            for xx in np.arange(x + 6, x + bw - 6, 16):
                if rng.random() < 0.28:
                    d.rectangle((xx, yy, xx + 7, yy + 9), fill=[(255, 70, 200), (40, 230, 255), (255, 220, 90)][rng.integers(3)])
    return np.asarray(img.filter(ImageFilter.GaussianBlur(4))).astype(np.float32)


def _scene(name: str) -> np.ndarray:
    if name == "neon_city":
        return _city()
    if name == "space":
        bg = np.zeros((H, W, 3), np.float32)
        for c, (x, y, r) in zip([(120, 40, 200), (30, 160, 220), (220, 60, 120)], [(160, 220, 300), (620, 160, 260), (520, 820, 340)]):
            bg = _glow(bg, x, y, r, c, 0.9)
        return _dots(bg, 450, (255, 255, 255), 0.4, 1.6, 3)
    if name == "golden":
        bg = _glow(_vgrad((255, 175, 95), (95, 40, 70)), W * 0.75, H * 0.33, 90, (255, 240, 200), 1.2)
        return bg
    if name == "royal":
        Y, X = np.ogrid[:H, :W]
        v = np.exp(-(((X - W / 2) ** 2) / (2 * 320 ** 2) + ((Y - H * 0.38) ** 2) / (2 * 460 ** 2)))[..., None]
        return np.array([28, 8, 12], np.float32) + v * np.array([130, 30, 36], np.float32)
    if name == "marble":
        return _glow(_vgrad((120, 118, 114), (40, 38, 36)), W / 2, H * 0.3, 380, (90, 90, 90))
    if name == "studio":
        return _glow(_vgrad((128, 132, 138), (52, 55, 60)), W / 2, H * 0.36, 360, (70, 70, 70))
    if name == "snow":
        bg = _vgrad((150, 185, 220), (40, 60, 95))
        return _dots(bg, 260, (255, 255, 255), 1.5, 5, 7, 0.9, blur=1)
    if name == "forest":
        bg = _vgrad((6, 28, 20), (2, 10, 8))
        bg = _glow(bg, W * 0.5, H * 0.2, 300, (40, 120, 80), 0.6)
        return _dots(bg, 70, (210, 255, 150), 2, 6, 11, 0.9, blur=3)
    if name == "desert":
        bg = _vgrad((250, 190, 120), (170, 110, 60))
        img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
        d = ImageDraw.Draw(img)
        for k, col in enumerate([(205, 140, 80), (185, 120, 65), (160, 100, 55)]):
            y0 = H * (0.62 + k * 0.1)
            d.polygon([(0, H), (0, y0)] + [(x, y0 - 40 * math.sin(x / (160 + 40 * k) + k)) for x in range(0, W + 20, 20)] + [(W, H)], fill=col)
        return np.asarray(img.filter(ImageFilter.GaussianBlur(3))).astype(np.float32)
    if name == "beach":
        sky = _vgrad((255, 170, 110), (255, 120, 120))
        sky[int(H * 0.55):] = _vgrad((40, 150, 190), (20, 80, 120))[int(H * 0.55):]
        return _glow(sky, W * 0.7, H * 0.5, 70, (255, 240, 190), 1.3)
    if name == "underwater":
        bg = _vgrad((40, 190, 210), (5, 60, 90))
        img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8)).convert("RGBA")
        layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for k in range(7):
            x = 60 + k * 110
            d.polygon([(x, 0), (x + 40, 0), (x + 160, H), (x + 60, H)], fill=(255, 255, 255, 28))
        img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(12)))
        return _dots(np.asarray(img.convert("RGB")).astype(np.float32), 60, (220, 255, 255), 2, 8, 5, 0.5)
    if name == "sakura":
        bg = _vgrad((255, 214, 230), (190, 120, 160))
        return _dots(bg, 140, [(255, 182, 213), (255, 228, 240), (244, 143, 177)], 3, 9, 9, 0.9, blur=1)
    if name == "confetti":
        bg = _vgrad((90, 40, 160), (40, 15, 80))
        bg = _dots(bg, 12, [(250, 204, 21), (34, 211, 197), (244, 114, 182)], 30, 60, 4, 0.85)
        return _dots(bg, 260, [(250, 204, 21), (34, 211, 197), (244, 114, 182), (255, 255, 255)], 2, 6, 8)
    if name == "watercolor" or name == "sketch":
        rng = _rng(2)
        paper = 238 + rng.normal(0, 4, (H, W, 1))
        return np.repeat(paper, 3, axis=2).astype(np.float32) * np.array([1.0, 0.99, 0.95], np.float32)
    if name == "comic":
        bg = _vgrad((255, 214, 40), (255, 140, 30))
        img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
        d = ImageDraw.Draw(img)
        cx, cy = W / 2, H * 0.35
        for k in range(24):
            a0, a1 = k * math.pi / 12, k * math.pi / 12 + math.pi / 24
            d.polygon([(cx, cy), (cx + 1200 * math.cos(a0), cy + 1200 * math.sin(a0)), (cx + 1200 * math.cos(a1), cy + 1200 * math.sin(a1))], fill=(255, 235, 120))
        return np.asarray(img).astype(np.float32)
    if name == "cartoon":
        return _glow(_vgrad((150, 210, 255), (255, 200, 230)), W / 2, H * 0.35, 300, (60, 60, 60))
    return _vgrad((30, 30, 30), (10, 10, 10))


# ------------------------------------------------------------- person treatments

def _rim(mask: np.ndarray, color, strength=1.0) -> np.ndarray:
    import cv2

    edge = cv2.GaussianBlur(mask, (0, 0), 3) - cv2.GaussianBlur(mask, (0, 0), 11)
    return np.clip(edge * 4, 0, 1)[..., None] * np.array(color, np.float32) * strength


def _grade(a: np.ndarray, mult, add=(0, 0, 0)) -> np.ndarray:
    return a * np.array(mult, np.float32) + np.array(add, np.float32)


def _paint(a: np.ndarray) -> np.ndarray:
    import cv2

    return cv2.stylization(a.astype(np.uint8), sigma_s=60, sigma_r=0.4).astype(np.float32)


def _toon(a: np.ndarray, levels=40, edges=True) -> np.ndarray:
    import cv2

    b = a.astype(np.uint8)
    for _ in range(5):
        b = cv2.bilateralFilter(b, 9, 75, 75)
    hsv = cv2.cvtColor(b, cv2.COLOR_RGB2HSV).astype(np.float32)
    hsv[..., 1] = np.clip(hsv[..., 1] * 1.45, 0, 255)
    b = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2RGB)
    b = (b // levels) * levels + levels // 2
    if edges:
        g = cv2.medianBlur(cv2.cvtColor(a.astype(np.uint8), cv2.COLOR_RGB2GRAY), 7)
        e = cv2.adaptiveThreshold(g, 255, cv2.ADAPTIVE_THRESH_MEAN_C, cv2.THRESH_BINARY, 11, 6)
        e = cv2.erode(e, np.ones((2, 2), np.uint8))
        b = cv2.bitwise_and(b, b, mask=e)
    return b.astype(np.float32)


def _duo(a: np.ndarray, dark, light) -> np.ndarray:
    g = (a @ np.array([0.299, 0.587, 0.114], np.float32)) / 255
    g = np.clip((g - 0.12) / 0.75, 0, 1)[..., None]
    return np.array(dark, np.float32) * (1 - g) + np.array(light, np.float32) * g


def _grain(a: np.ndarray, amount, seed=1) -> np.ndarray:
    return a + _rng(seed).normal(0, amount, a.shape[:2])[..., None]


def _vignette(a: np.ndarray, k=0.55) -> np.ndarray:
    Y, X = np.ogrid[:H, :W]
    d = np.sqrt(((X - W / 2) / (W / 2)) ** 2 + ((Y - H * 0.42) / (H * 0.6)) ** 2)
    return a * np.clip(1 - k * d ** 2, 0, 1)[..., None]


def _frame(img: Image.Image) -> Image.Image:
    d = ImageDraw.Draw(img)
    for k, col in enumerate([(110, 78, 20), (236, 192, 92), (150, 106, 28), (252, 218, 124), (120, 85, 22)]):
        d.rectangle((k * 5, k * 5, W - 1 - k * 5, H - 1 - k * 5), outline=col, width=5)
    return img


def apply(effect: str, selfie: Image.Image, variant: int = 0, mask: np.ndarray | None = None) -> Image.Image:
    """Render one look. `variant` shifts colours slightly so 4 versions differ. Pass `mask`
    (from person_mask) when rendering several versions of the same selfie."""
    import cv2

    a = np.asarray(selfie).astype(np.float32)
    hue = [0, 10, -10, 18, -18, 6, -6, 24][variant % 8]
    full_frame = effect in ("noir", "film70", "popart")
    if full_frame:
        m = None
    else:
        m = mask if mask is not None else person_mask(selfie)
        M = m[..., None]

    if effect == "noir":
        g = cv2.createCLAHE(3.0, (8, 8)).apply(cv2.cvtColor(a.astype(np.uint8), cv2.COLOR_RGB2GRAY)).astype(np.float32)
        g = np.clip((g - 35) * 1.3, 0, 255)
        out = _vignette(_grain(np.repeat(g[..., None], 3, 2), 8, variant), 0.75)
    elif effect == "film70":
        f = _grade(a, (1.06, 0.98, 0.82), (34, 26, 18)) * 0.86
        out = _vignette(_grain(f, 7, variant), 0.35)
    elif effect == "popart":
        s = cv2.resize(a, (W // 2, H // 2))
        pal = [((120, 20, 200), (80, 240, 255)), ((230, 40, 40), (255, 255, 150)), ((20, 90, 150), (120, 255, 200)), ((240, 130, 30), (250, 200, 255))]
        pal = pal[variant % 4:] + pal[:variant % 4]
        t = [_duo(s, d, l) for d, l in pal]
        out = np.vstack([np.hstack(t[:2]), np.hstack(t[2:])])
    else:
        bg = _scene(effect)
        person = a
        if effect == "royal":
            person = _grade(_paint(a), (1.08, 1.0, 0.86))
        elif effect == "neon_city":
            person = _duo(a, (40, 10, 60), (255, 200, 255)) * 0.55 + a * 0.45
        elif effect == "space":
            person = _grade(a, (0.85, 0.95, 1.12))
        elif effect == "golden":
            person = _grade(a, (1.12, 0.98, 0.82), (8, 2, 0))
        elif effect == "marble":
            g = cv2.bilateralFilter(a.astype(np.uint8), 9, 60, 60).astype(np.float32) @ np.array([0.299, 0.587, 0.114], np.float32)
            person = np.repeat(np.clip(g * 1.15 + 30, 0, 255)[..., None], 3, 2) * np.array([1.0, 0.99, 0.96], np.float32)
        elif effect == "studio":
            person = _grade(a, (1.04, 1.02, 1.0), (4, 4, 4))
        elif effect == "snow":
            person = _grade(a, (0.92, 0.98, 1.1))
        elif effect == "forest":
            person = _grade(a, (0.95, 1.05, 0.92))
        elif effect in ("desert", "beach"):
            person = _grade(a, (1.1, 1.0, 0.85))
        elif effect == "underwater":
            person = _grade(a, (0.75, 1.02, 1.12), (0, 10, 18))
        elif effect == "sakura":
            person = _grade(a, (1.05, 0.98, 1.02), (8, 0, 6))
        elif effect == "confetti":
            person = _grade(a, (1.05, 1.0, 1.05))
        elif effect == "cartoon":
            person = _toon(a, 36, edges=False)
        elif effect == "comic":
            person = _toon(a, 56, edges=True)
        elif effect == "watercolor":
            p = cv2.stylization(a.astype(np.uint8), sigma_s=80, sigma_r=0.6).astype(np.float32)
            person = p * 0.85 + 255 * 0.15
            M = np.clip(cv2.GaussianBlur(m, (0, 0), 9) * 1.3, 0, 1)[..., None]
        elif effect == "sketch":
            g, _ = cv2.pencilSketch(a.astype(np.uint8), sigma_s=40, sigma_r=0.06, shade_factor=0.04)
            person = np.repeat(g[..., None].astype(np.float32), 3, 2)
            M = np.clip(cv2.GaussianBlur(m, (0, 0), 6) * 1.2, 0, 1)[..., None]
        out = bg * (1 - M) + person * M
        rim = {"neon_city": (255, 80, 220), "space": (150, 200, 255), "golden": (255, 190, 110), "forest": (200, 255, 170),
               "underwater": (160, 255, 255), "snow": (220, 240, 255), "desert": (255, 210, 140), "beach": (255, 200, 150),
               "confetti": (255, 230, 150), "royal": (255, 200, 120)}.get(effect)
        if rim:
            out = out + _rim(m, rim, 0.8)
        if effect in ("royal",):
            out = _vignette(out, 0.4)

    if hue:  # small colour shift between versions
        hsv = cv2.cvtColor(np.clip(out, 0, 255).astype(np.uint8), cv2.COLOR_RGB2HSV)
        if effect not in ("noir", "sketch", "marble"):
            hsv[..., 0] = (hsv[..., 0].astype(int) + hue // 2) % 180
        out = cv2.cvtColor(hsv, cv2.COLOR_HSV2RGB).astype(np.float32)
    img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    if effect == "royal":
        img = _frame(img)
    return img
