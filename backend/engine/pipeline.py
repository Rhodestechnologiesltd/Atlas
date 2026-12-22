"""One call from uploads to finished reel, reporting progress as it goes."""
from __future__ import annotations

import os
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from typing import Callable

from . import analyze, music, plan, render
from .edits import EditOptions
from .media import MediaError, MediaItem, load_item

Progress = Callable[..., None]  # (stage, overall 0..1, message, **extra: item / shot / preview)


@dataclass
class ReelRequest:
    files: list[tuple[str, str]]  # (path on disk, original name)
    vibe: str = "energetic"
    seconds: float = 30  # 0 = let the material decide
    title: str | None = None
    song: str | None = None  # optional user audio file
    edit: EditOptions | None = None
    aspect: str = "9:16"
    recipe: str | None = None  # recipe id: fixed slots, look, cuts and title style
    watermark: bool = False  # free plan: small "Made with AtLast" mark


@dataclass
class ReelResult:
    video: str
    poster: str
    duration: float
    summary: dict
    shots: list[dict]


def make_reel(req: ReelRequest, workdir: str, progress: Progress) -> ReelResult:
    from .recipes import RECIPES, fit_beats
    from .titles import TitleStyle

    recipe = RECIPES.get(req.recipe) if req.recipe else None
    if req.recipe and not recipe:
        raise ValueError(f"unknown recipe {req.recipe}")
    if recipe:  # the recipe decides the music style, the length, the look and the order
        req.vibe = recipe.vibe
        req.edit = req.edit or EditOptions()
        if req.edit.look == "none":
            req.edit.look = recipe.look
        req.edit.order = "manual"
        if not req.edit.manual_order:
            req.edit.manual_order = list(range(len(req.files)))
        req.title = req.title if req.title is not None else recipe.title
    if req.aspect not in plan.ASPECTS:
        raise ValueError(f"aspect must be one of {list(plan.ASPECTS)}")
    if req.vibe not in music.VIBES:
        raise ValueError(f"unknown vibe {req.vibe}")
    os.makedirs(workdir, exist_ok=True)

    # 1. Read every file.
    progress("reading", 0.02, f"Reading {len(req.files)} files")
    items: list[MediaItem] = []
    skipped: list[str] = []
    for n, (path, name) in enumerate(req.files):
        try:
            items.append(load_item(path, name, n))
        except MediaError:
            skipped.append(name)
    if not items:
        raise ValueError("None of the files could be read as a photo or video.")

    # 2. Analyse (2 workers: decoding is mostly in ffmpeg / numpy, which release the GIL).
    done = 0

    def work(it: MediaItem) -> None:
        nonlocal done
        try:
            (analyze.analyze_photo if it.kind == "photo" else analyze.analyze_video)(it)
        except Exception:  # noqa: BLE001
            it.dropped = "could not be analysed"
        done += 1
        progress("analyzing", 0.03 + 0.22 * done / len(items), f"Finding the best moments · {done}/{len(items)}",
                 item=it.order)

    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(work, items))

    # 3. Soundtrack: the user's song (beats detected) or one composed for this reel.
    progress("music", 0.26, "Composing the soundtrack" if not req.song else "Finding the beat in your song")
    recipe_beats = fit_beats(recipe, len(req.edit.manual_order) if recipe else 0) if recipe else None
    if recipe:
        budget = sum(recipe_beats) * 60 / music.VIBES[recipe.vibe].bpm + 1
    else:
        budget = req.seconds if req.seconds > 0 else plan.MAX_SECONDS
    track_path = os.path.join(workdir, "music.wav")
    if req.song:
        track = music.analyze_song(req.song, budget + 2, track_path)
    else:
        track = music.generate(req.vibe, budget + 2, track_path)

    # 4. Edit.
    progress("editing", 0.30, f"Cutting to the beat · {track.bpm:.0f} BPM")
    p = plan.build(items, req.vibe, req.seconds, track.beats, track.bpm, req.edit,
                   size=plan.ASPECTS[req.aspect], recipe_beats=recipe_beats,
                   flash=bool(recipe and recipe.transition == "flash"),
                   transition=(("fade" if recipe.transition == "fade" else "cut") if recipe else None))
    if not req.song:  # regenerate at the exact length so the ending resolves on time
        track = music.generate(req.vibe, p.duration, track_path)

    # 5. Render.
    out = os.path.join(workdir, "reel.mp4")

    light_words = {"night": "night shot brightened", "golden": "evening light kept warm",
                   "morning": "morning light balanced", "day": "light and colour balanced"}

    def render_progress(f: float, shot: int | None = None, preview: str | None = None) -> None:
        if f < 1 and shot is not None:
            s = p.shots[shot]
            progress("rendering", 0.32 + 0.55 * f, f"Shot {shot + 1}/{len(p.shots)} · {light_words[s.grade.light]}",
                     item=s.item.order, shot=shot, preview=preview, light=s.grade.light)
        elif f >= 1:
            progress("finishing", 0.97, "Mixing music and exporting")

    style = TitleStyle.from_dict(recipe.title_style) if recipe else TitleStyle(kind="minimal")
    render.render_all(p, track.path, out, req.title, workdir, loudnorm=bool(req.song), progress=render_progress,
                      title_style=style, watermark=req.watermark)
    poster = os.path.join(workdir, "poster.jpg")
    render.poster(out, poster, at=min(1.0, p.duration / 2))

    summary = {**p.notes, "skipped_unreadable": len(skipped), "duration": round(p.duration, 2),
               "vibe": req.vibe, "music": track.source, "aspect": req.aspect,
               "recipe": recipe.id if recipe else None}
    shots = [{"name": s.item.name, "kind": s.item.kind, "start": round(s.start, 3), "duration": round(s.duration, 3),
              "src_start": round(s.src_start, 2), "framing": s.framing, "brightened": s.grade.brightened,
              "light": s.grade.light, "order": s.item.order}
             for s in p.shots]
    # Clean up intermediates; keep the reel, poster and music.
    for f in os.listdir(workdir):
        if f.startswith("shot_") or f in ("clips.txt", "title.txt", "title.png"):  # previews/ is kept
            os.remove(os.path.join(workdir, f))
    progress("done", 1.0, "Your reel is ready")
    return ReelResult(out, poster, p.duration, summary, shots)
