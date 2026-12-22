"""Animated title cards for reels and recipes, drawn with Pillow (no ffmpeg drawtext needed).

A style says which fonts and colours to use and how the title moves:
  slam   - big condensed letters that punch in (scale 1.5 -> 1) on the first beat
  script - handwritten line that fades up under a small label
  stack  - two lines, big word over a script word
  outline- hollow letters with a soft glow
  minimal- clean sans, letter-spaced
  retro  - warm serif with a drop shadow, like an old film title
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts")
FONT_FILES = {
    "display": "BebasNeue-Regular.ttf",
    "script": "Caveat-Bold.ttf",
    "serif": "Fraunces-Italic-Medium.ttf",
    "serif_bold": "Fraunces-SemiBold.ttf",
    "sans": "Manrope-ExtraBold.ttf",
    "sans_medium": "Manrope-SemiBold.ttf",
    "legacy": "InterDisplay-Bold.otf",
}


@dataclass
class TitleStyle:
    kind: str = "minimal"  # slam | script | stack | outline | minimal | retro
    color: str = "#FFFFFF"
    accent: str = "#F4C95D"
    sub: str = ""  # optional small second line (e.g. "mauritius edition")
    position: float = 0.42  # vertical centre, 0..1
    extra: dict = field(default_factory=dict)

    @staticmethod
    def from_dict(d: dict | None) -> "TitleStyle":
        d = d or {}
        return TitleStyle(kind=str(d.get("kind", "minimal")), color=str(d.get("color", "#FFFFFF")),
                          accent=str(d.get("accent", "#F4C95D")), sub=str(d.get("sub", ""))[:40],
                          position=float(d.get("position", 0.42)))


def _font(key: str, size: int) -> ImageFont.FreeTypeFont:
    path = os.path.join(FONTS, FONT_FILES[key])
    if not os.path.exists(path):
        path = os.path.join(FONTS, FONT_FILES["legacy"])
    return ImageFont.truetype(os.path.abspath(path), size)


def _rgb(hex_color: str, alpha: int = 255) -> tuple[int, int, int, int]:
    h = hex_color.lstrip("#")
    if len(h) != 6:
        h = "FFFFFF"
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha


def _fit(draw: ImageDraw.ImageDraw, text: str, key: str, size: int, max_w: float, min_size: int = 36):
    font = _font(key, size)
    while draw.textlength(text, font=font) > max_w and size > min_size:
        size -= 4
        font = _font(key, size)
    return font


def _shadowed(img: Image.Image, xy, text, font, fill, shadow=(0, 0, 0, 150), blur=8, dy=6, stroke=None):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).text((xy[0], xy[1] + dy), text, font=font, fill=shadow)
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))
    d = ImageDraw.Draw(img)
    if stroke:
        d.text(xy, text, font=font, fill=(0, 0, 0, 0), stroke_width=stroke[0], stroke_fill=stroke[1])
    else:
        d.text(xy, text, font=font, fill=fill)


def render_title(text: str, style: TitleStyle, size: tuple[int, int], out: str) -> None:
    """Draw the title onto a transparent PNG the size of the video."""
    W, H = size
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    text = text.strip()[:40]
    unit = min(W, H)  # sizes scale with the short side so 16:9 and 9:16 look alike
    cy = H * style.position
    color, accent = _rgb(style.color), _rgb(style.accent)
    k = style.kind

    if k in ("slam", "stack"):
        word = text.upper()
        font = _fit(draw, word, "display", int(unit * 0.28), W - unit * 0.12)
        bbox = draw.textbbox((0, 0), word, font=font)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        x, y = (W - tw) / 2 - bbox[0], cy - th / 2 - bbox[1]
        _shadowed(img, (x, y), word, font, color, blur=14, dy=10)
        if style.sub or k == "stack":
            sub = style.sub or ""
            if sub:
                sf = _fit(draw, sub, "script", int(unit * 0.12), W - unit * 0.2)
                sw = draw.textlength(sub, font=sf)
                _shadowed(img, ((W - sw) / 2, y + bbox[3] - unit * 0.02), sub, sf, accent, blur=6, dy=4)
    elif k == "script":
        font = _fit(draw, text, "script", int(unit * 0.17), W - unit * 0.14)
        tw = draw.textlength(text, font=font)
        _shadowed(img, ((W - tw) / 2, cy - unit * 0.1), text, font, color, blur=8, dy=5)
        if style.sub:
            sf = _font("sans_medium", int(unit * 0.035))
            label = " ".join(style.sub.upper())
            sw = draw.textlength(label, font=sf)
            _shadowed(img, ((W - sw) / 2, cy + unit * 0.1), label, sf, accent, blur=4, dy=2)
    elif k == "outline":
        word = text.upper()
        font = _fit(draw, word, "display", int(unit * 0.26), W - unit * 0.12)
        bbox = draw.textbbox((0, 0), word, font=font)
        x, y = (W - (bbox[2] - bbox[0])) / 2 - bbox[0], cy - (bbox[3] - bbox[1]) / 2 - bbox[1]
        glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(glow).text((x, y), word, font=font, fill=(0, 0, 0, 0), stroke_width=int(unit * 0.012),
                                  stroke_fill=accent)
        img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(unit * 0.015)))
        ImageDraw.Draw(img).text((x, y), word, font=font, fill=(0, 0, 0, 0), stroke_width=max(2, int(unit * 0.004)),
                                 stroke_fill=color)
    elif k == "retro":
        font = _fit(draw, text, "serif", int(unit * 0.14), W - unit * 0.14)
        tw = draw.textlength(text, font=font)
        x, y = (W - tw) / 2, cy - unit * 0.08
        ImageDraw.Draw(img).text((x + unit * 0.008, y + unit * 0.008), text, font=font, fill=_rgb(style.accent, 230))
        _shadowed(img, (x, y), text, font, color, blur=4, dy=2)
        if style.sub:
            sf = _font("sans_medium", int(unit * 0.035))
            label = "  ".join(style.sub.upper().split())
            sw = draw.textlength(label, font=sf)
            _shadowed(img, ((W - sw) / 2, y + unit * 0.2), label, sf, color, blur=3, dy=2)
    else:  # minimal
        font = _fit(draw, text, "sans", int(unit * 0.095), W - unit * 0.12)
        tw = draw.textlength(text, font=font)
        _shadowed(img, ((W - tw) / 2, cy - unit * 0.05), text, font, color, shadow=(6, 20, 18, 170))
        if style.sub:
            sf = _font("script", int(unit * 0.07))
            sw = draw.textlength(style.sub, font=sf)
            _shadowed(img, ((W - sw) / 2, cy + unit * 0.07), style.sub, sf, accent, blur=4, dy=3)
    img.save(out)


def overlay_filter(style: TitleStyle, idx: int, total: float, fps: int) -> str:
    """ffmpeg filter for the title input [idx:v] -> [ttl]: how it enters and leaves."""
    end = min(3.0, max(total - 0.4, 1.0))
    base = f"[{idx}:v]format=rgba"
    if style.kind in ("slam", "stack"):
        # Punch in from 150% to 100% in 0.25 s, hold, fade out.
        return (f"{base},scale=w='iw*(1+0.5*max(0\\,1-t/0.25))':h=-1:eval=frame,"
                f"fade=t=in:st=0:d=0.12:alpha=1,fade=t=out:st={end - 0.4:.2f}:d=0.4:alpha=1[ttl];")
    return (f"{base},fade=t=in:st=0.25:d=0.55:alpha=1,"
            f"fade=t=out:st={end - 0.5:.2f}:d=0.5:alpha=1[ttl];")


def render_watermark(size: tuple[int, int], out: str) -> None:
    """Free plan: a small 'Made with AtLast' in the lower right corner."""
    W, H = size
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    unit = min(W, H)
    font = _font("sans", int(unit * 0.032))
    text = "Made with AtLast"
    d = ImageDraw.Draw(img)
    tw = d.textlength(text, font=font)
    x, y = W - tw - unit * 0.05, H - unit * 0.1
    _shadowed(img, (x, y), text, font, (234, 246, 242, 200), shadow=(0, 0, 0, 140), blur=4, dy=2)
    img.save(out)
