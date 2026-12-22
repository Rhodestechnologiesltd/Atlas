"""Rendering: each shot becomes a 1080x1920 30 fps clip, then the clips are joined on the beat,
the soundtrack and title are added, and one H.264 MP4 comes out."""
from __future__ import annotations

import os
import subprocess
from typing import Callable

import numpy as np
from PIL import Image, ImageFilter, ImageOps

from .color import BT709_TAGS, SET_BT709, open_srgb, sdr_chain
from .media import run
from .plan import FPS, OUT_H, OUT_W, Plan, Shot
from .titles import TitleStyle, overlay_filter, render_title

FONT = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts", "InterDisplay-Bold.otf")
X264 = ["-c:v", "libx264", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-r", str(FPS), *BT709_TAGS]


def _ease(p: np.ndarray | float, kind: str):
    if kind == "out":
        return 1 - (1 - p) ** 3
    return p * p * (3 - 2 * p)  # smoothstep


def _open_graded(shot: Shot, long_edge: int) -> Image.Image:
    im = open_srgb(shot.item.path)
    im.thumbnail((long_edge, long_edge), Image.LANCZOS)
    if shot.grade.denoise > 0.05:  # night shots: smooth sensor grain before brightening it
        im = Image.blend(im, im.filter(ImageFilter.MedianFilter(3)), min(0.2 + 0.5 * shot.grade.denoise, 0.7))
    rgb = np.asarray(im, dtype=np.float32) / 255
    out = shot.grade.apply(rgb)
    return Image.fromarray((out * 255 + 0.5).astype(np.uint8))


def _encoder(path: str, frames: int, size: tuple[int, int] = (OUT_W, OUT_H)) -> subprocess.Popen:
    OUT_W, OUT_H = size  # noqa: N806
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{OUT_W}x{OUT_H}",
           "-r", str(FPS), "-i", "-", "-frames:v", str(frames),
           "-vf", f"scale=out_color_matrix=bt709:out_range=tv,{SET_BT709}", *X264, "-crf", "17", path]
    return subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)


def _finish(proc: subprocess.Popen) -> None:
    proc.stdin.close()
    err = proc.stderr.read()
    if proc.wait() != 0:
        raise RuntimeError(f"encode failed: {err.decode(errors='ignore')[-400:]}")


def render_photo(shot: Shot, out: str) -> None:
    OUT_W, OUT_H = shot.size  # noqa: N806
    frames = max(1, round(shot.render_len * FPS))
    m = shot.motion
    zmax = max(m["z0"], m["z1"])
    if shot.framing == "cover":
        # Source scaled so the most-zoomed crop is still ~1:1 with the output pixels.
        src = _open_graded(shot, int(max(OUT_W, OUT_H) * zmax * 1.15 * max(1, shot.item.aspect)))
        sw, sh = src.size
        base = min(sw / OUT_W, sh / OUT_H)  # crop size (in source px) at zoom 1 covers 9:16
        proc = _encoder(out, frames, shot.size)
        for f in range(frames):
            p = _ease(f / max(frames - 1, 1), m["ease"])
            z = m["z0"] + (m["z1"] - m["z0"]) * p
            cx = m["c0"][0] + (m["c1"][0] - m["c0"][0]) * p
            cy = m["c0"][1] + (m["c1"][1] - m["c0"][1]) * p
            w, h = OUT_W * base / z, OUT_H * base / z
            x0 = min(max(cx * sw - w / 2, 0), sw - w)
            y0 = min(max(cy * sh - h / 2, 0), sh - h)
            frame = src.transform((OUT_W, OUT_H), Image.EXTENT, (x0, y0, x0 + w, y0 + h), Image.BILINEAR)
            proc.stdin.write(frame.tobytes())
        _finish(proc)
        return

    # fit_blur: the whole photo, gently zooming, over a blurred, darkened fill of itself.
    src = _open_graded(shot, 2200)
    sw, sh = src.size
    scale = min(OUT_W / sw, OUT_H / sh)
    fill = src.copy()
    fs = max(OUT_W / sw, OUT_H / sh)
    fill = fill.resize((int(sw * fs) + 2, int(sh * fs) + 2), Image.BILINEAR)
    left, top = (fill.width - OUT_W) // 2, (fill.height - OUT_H) // 2
    fill = fill.crop((left, top, left + OUT_W, top + OUT_H)).filter(ImageFilter.GaussianBlur(40))
    fill = Image.fromarray((np.asarray(fill, dtype=np.float32) * 0.55).astype(np.uint8))
    proc = _encoder(out, frames, shot.size)
    z0, z1 = (1.0, 1.06) if m["z0"] <= m["z1"] else (1.06, 1.0)
    for f in range(frames):
        p = _ease(f / max(frames - 1, 1), m["ease"])
        z = z0 + (z1 - z0) * p
        fw, fh = int(sw * scale * z), int(sh * scale * z)
        fg = src.resize((fw, fh), Image.BILINEAR)
        frame = fill.copy()
        frame.paste(fg, ((OUT_W - fw) // 2, (OUT_H - fh) // 2))
        proc.stdin.write(frame.tobytes())
    _finish(proc)


def render_video(shot: Shot, out: str) -> None:
    OUT_W, OUT_H = shot.size  # noqa: N806
    frames = max(1, round(shot.render_len * FPS))
    cx, cy = shot.item.stats.get("center", (0.5, 0.5))
    grade = sdr_chain(shot.item.hdr, shot.item.height) + shot.grade.ffmpeg_filter()
    if shot.stabilize:
        grade = f"deshake=rx=32:ry=32,{grade}"
    if shot.framing == "cover":
        vf = (f"scale={OUT_W}:{OUT_H}:force_original_aspect_ratio=increase,"
              f"crop={OUT_W}:{OUT_H}:(iw-{OUT_W})*{cx:.3f}:(ih-{OUT_H})*{cy:.3f},{grade}")
        graph = ["-vf", f"{vf},fps={FPS},setsar=1,{SET_BT709},tpad=stop_mode=clone:stop_duration=2"]
    else:
        graph = ["-filter_complex",
                 f"[0:v]{grade},fps={FPS},split[a][b];"
                 f"[a]scale={OUT_W // 4}:{OUT_H // 4}:force_original_aspect_ratio=increase,"
                 f"crop={OUT_W // 4}:{OUT_H // 4},gblur=sigma=12,eq=brightness=-0.12,"
                 f"scale={OUT_W}:{OUT_H}[bg];"
                 f"[b]scale={OUT_W}:{OUT_H}:force_original_aspect_ratio=decrease[fg];"
                 f"[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1,{SET_BT709},tpad=stop_mode=clone:stop_duration=2"]
    run(["ffmpeg", "-v", "error", "-y", "-ss", f"{shot.src_start:.3f}", "-i", shot.item.path, "-an",
         *graph, "-frames:v", str(frames), *X264, "-crf", "17", out], capture=False)


def assemble(plan: Plan, clips: list[str], music: str, out: str, title: str | None, workdir: str,
             loudnorm: bool, title_style: TitleStyle | None = None, watermark: bool = False) -> None:
    total = plan.duration
    inputs: list[str] = []
    if plan.transition == "fade" and len(clips) > 1:
        for c in clips:
            inputs += ["-i", c]
        parts, prev, offset = [], "0:v", 0.0
        for i in range(1, len(clips)):
            offset += plan.shots[i - 1].duration
            label = f"x{i}"
            parts.append(f"[{prev}][{i}:v]xfade=transition=fade:duration={plan.fade:.3f}:offset={offset:.3f}[{label}]")
            prev = label
        vchain = ";".join(parts) + f";[{prev}]"
        music_idx = len(clips)
    else:
        lst = os.path.join(workdir, "clips.txt")
        with open(lst, "w") as f:
            f.writelines(f"file '{os.path.abspath(c)}'\n" for c in clips)
        inputs += ["-f", "concat", "-safe", "0", "-i", lst]
        vchain = "[0:v]"
        music_idx = 1

    # Title: drawn with Pillow into a transparent PNG and faded over the first seconds.
    # (Not ffmpeg's drawtext, which many ffmpeg builds, e.g. Homebrew's, leave out.)
    title_chain = ""
    if title:
        png = os.path.join(workdir, "title.png")
        style = title_style or TitleStyle()
        render_title(title, style, plan.size, png)
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{min(total, 3.2):.3f}", "-i", png]
        t_idx = music_idx
        music_idx += 1
        title_chain = overlay_filter(style, t_idx, total, FPS)
        vchain = (f"{title_chain}{vchain}format=yuv420p[base];"
                  f"[base][ttl]overlay=x=(W-w)/2:y=(H-h)/2:eof_action=pass,")
    if watermark:
        from .titles import render_watermark

        wm = os.path.join(workdir, "watermark.png")
        render_watermark(plan.size, wm)
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{total:.3f}", "-i", wm]
        w_idx = music_idx
        music_idx += 1
        vchain = f"[{w_idx}:v]format=rgba[wm];{vchain}format=yuv420p[pre];[pre][wm]overlay=0:0:eof_action=repeat,"
    post = f"{SET_BT709},format=yuv420p"
    if plan.flash and len(plan.shots) > 1:
        # A quick white flash on every cut (recipes with "flash" transitions).
        cuts = [s.start for s in plan.shots[1:]]
        cond = "+".join(f"between(t\\,{c - 0.02:.3f}\\,{c + 0.07:.3f})" for c in cuts[:60])
        post = f"drawbox=x=0:y=0:w=iw:h=ih:color=white@0.55:t=fill:enable='{cond}'," + post
    audio = f"[{music_idx}:a]atrim=0:{total:.3f},asetpts=PTS-STARTPTS"
    if loudnorm:
        audio += ",loudnorm=I=-14:TP=-1.5:LRA=11"
    audio += f",afade=t=out:st={max(total - 1.2, 0):.3f}:d=1.2[a]"
    graph = f"{vchain}{post},trim=0:{total:.3f},setpts=PTS-STARTPTS[v];{audio}"
    run(["ffmpeg", "-v", "error", "-y", *inputs, "-i", music, "-filter_complex", graph,
         "-map", "[v]", "-map", "[a]", *X264, "-crf", "20", "-profile:v", "high",
         "-c:a", "aac", "-b:a", "192k", "-ar", "44100", "-movflags", "+faststart", "-t", f"{total:.3f}", out],
        capture=False, timeout=1800)


def _title_png(text: str, out: str, size: tuple[int, int] = (OUT_W, OUT_H)) -> None:
    OUT_W, OUT_H = size  # noqa: N806
    from PIL import ImageDraw, ImageFont

    img = Image.new("RGBA", (OUT_W, OUT_H), (0, 0, 0, 0))
    size = 104
    font = ImageFont.truetype(os.path.abspath(FONT), size)
    draw = ImageDraw.Draw(img)
    while draw.textlength(text, font=font) > OUT_W - 120 and size > 48:  # long titles shrink to fit
        size -= 6
        font = ImageFont.truetype(os.path.abspath(FONT), size)
    w = draw.textlength(text, font=font)
    x, y = (OUT_W - w) / 2, OUT_H * 0.42
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).text((x, y + 6), text, font=font, fill=(15, 30, 61, 190))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(6)))
    ImageDraw.Draw(img).text((x, y), text, font=font, fill=(255, 255, 255, 255))
    img.save(out)


def poster(video: str, out: str, at: float = 1.0) -> None:
    run(["ffmpeg", "-v", "error", "-y", "-ss", f"{at:.2f}", "-i", video, "-frames:v", "1",
         "-vf", "scale=540:-2", "-q:v", "3", out], capture=False)


def shot_preview(clip: str, at: float, out: str) -> None:
    """A small still of a finished shot, so the app can show the work as it happens."""
    run(["ffmpeg", "-v", "error", "-y", "-ss", f"{max(at, 0):.2f}", "-i", clip, "-frames:v", "1",
         "-vf", "scale=360:-2", "-q:v", "4", out], capture=False)


def render_all(plan: Plan, music: str, out: str, title: str | None, workdir: str, loudnorm: bool,
               progress: Callable[..., None], title_style: TitleStyle | None = None,
               watermark: bool = False) -> None:
    clips = []
    prev_dir = os.path.join(workdir, "previews")
    os.makedirs(prev_dir, exist_ok=True)
    for i, shot in enumerate(plan.shots):
        progress(i / (len(plan.shots) + 1), shot=i)
        path = os.path.join(workdir, f"shot_{i:03d}.mp4")
        (render_photo if shot.item.kind == "photo" else render_video)(shot, path)
        clips.append(path)
        pv = os.path.join(prev_dir, f"{i}.jpg")
        try:
            shot_preview(path, min(shot.duration * 0.6, shot.render_len - 0.1), pv)
        except Exception:  # noqa: BLE001 - a preview is a nicety, never a failure
            pv = None
        progress((i + 1) / (len(plan.shots) + 1), shot=i, preview=pv)
    assemble(plan, clips, music, out, title, workdir, loudnorm, title_style, watermark)
    progress(1.0)
