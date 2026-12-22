"""Colour management: every shot ends up as standard-range BT.709 / sRGB.

iPhones shoot HDR video (HLG, BT.2020) and wide-gamut Display P3 photos. Mixed into an SDR reel
without conversion, the reel inherits HDR tags and the phone over-saturates everything (red skin,
glowing oranges). These helpers convert both to standard colour and tag the output correctly.
"""
from __future__ import annotations

import io
import subprocess
from functools import lru_cache

from PIL import Image, ImageCms, ImageOps

HDR_TRANSFERS = {"arib-std-b67", "smpte2084"}  # HLG, PQ
BT709_TAGS = ["-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv"]
SET_BT709 = "setparams=colorspace=bt709:color_primaries=bt709:color_trc=bt709:range=tv"

_SRGB = ImageCms.createProfile("sRGB")


@lru_cache(maxsize=1)
def _filters() -> str:
    try:
        return subprocess.run(["ffmpeg", "-hide_banner", "-filters"], capture_output=True, text=True, timeout=20).stdout
    except Exception:  # noqa: BLE001
        return ""


def has_filter(name: str) -> bool:
    return f" {name} " in _filters()


def sdr_chain(hdr: bool, height: int) -> str:
    """ffmpeg filters (ending in a comma) that bring an HDR clip to SDR BT.709. Empty for SDR clips."""
    if not hdr:
        return ""
    pre = "scale=-2:1920," if height > 1920 else ""  # tone-map fewer pixels: 4K -> 1920 tall first
    if has_filter("zscale") and has_filter("tonemap"):
        return (pre + "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,"
                "tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p,")
    # ffmpeg built without zimg (e.g. some Homebrew builds): primaries conversion plus a lift to
    # compensate for the flatter HLG curve. Close, and far better than leaving HDR tags in place.
    return pre + "colorspace=all=bt709:iall=bt2020:itrc=bt2020-10:fast=0,eq=gamma=0.9:saturation=1.3:contrast=1.08,"


def hdr_method() -> str:
    return "tonemap" if has_filter("zscale") and has_filter("tonemap") else "approximate"


def open_srgb(path: str) -> Image.Image:
    """Open a photo upright, in RGB, converted from its embedded profile (e.g. Display P3) to sRGB."""
    im = Image.open(path)
    im = ImageOps.exif_transpose(im)
    icc = im.info.get("icc_profile")
    if im.mode not in ("RGB", "RGBA"):
        im = im.convert("RGB")
    if icc:
        try:
            src = ImageCms.ImageCmsProfile(io.BytesIO(icc))
            im = ImageCms.profileToProfile(im.convert("RGB"), src, _SRGB, outputMode="RGB",
                                           renderingIntent=ImageCms.Intent.PERCEPTUAL)
        except Exception:  # noqa: BLE001 - a broken profile: fall back to the raw values
            pass
    return im.convert("RGB")
