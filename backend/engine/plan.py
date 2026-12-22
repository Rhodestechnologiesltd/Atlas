"""The editor: decides which items make the reel, in what order, for how long, and how each
shot moves. Every cut lands on a beat of the soundtrack."""
from __future__ import annotations

from dataclasses import dataclass, field

from . import edits as E
from .analyze import Grade, best_windows, hamming
from .media import MediaItem
from .music import VIBES

FPS = 30
OUT_W, OUT_H = 1080, 1920  # default (9:16)
# Every size the app can export. The long side stays 1920 or the short side 1080.
ASPECTS = {"9:16": (1080, 1920), "4:5": (1080, 1350), "1:1": (1080, 1080), "16:9": (1920, 1080)}
MIN_SECONDS, MAX_SECONDS = 8.0, 90.0


@dataclass
class Shot:
    item: MediaItem
    start: float  # timeline position (s)
    duration: float  # on-screen time before the next cut (s)
    src_start: float = 0.0  # videos: where in the clip the shot starts
    framing: str = "cover"  # cover | fit_blur
    motion: dict = field(default_factory=dict)  # photos: zoom/pan keyframes
    grade: Grade = field(default_factory=Grade)
    render_len: float = 0.0  # duration + transition overlap
    stabilize: bool = False
    size: tuple[int, int] = (OUT_W, OUT_H)


@dataclass
class Plan:
    shots: list[Shot]
    duration: float
    bpm: float
    transition: str  # cut | fade
    fade: float  # seconds of overlap for fades
    dropped: list[MediaItem]
    notes: dict
    size: tuple[int, int] = (OUT_W, OUT_H)
    flash: bool = False  # white flash on every cut (recipes)


def _dedupe(items: list[MediaItem]) -> list[MediaItem]:
    """Near-identical photos (bursts, retakes): keep the best one."""
    kept: list[MediaItem] = []
    for it in sorted(items, key=lambda i: -i.score):
        twin = next((k for k in kept if k.kind == it.kind == "photo"
                     and hamming(k.stats["hash"], it.stats["hash"]) <= 6), None)
        if twin:
            it.dropped = f"near-duplicate of {twin.name}"
        else:
            kept.append(it)
    return kept


def _chronological(items: list[MediaItem]) -> list[MediaItem]:
    if items and all(i.taken_at for i in items):
        return sorted(items, key=lambda i: (i.taken_at, i.order))
    return sorted(items, key=lambda i: i.order)


def _framing(item: MediaItem, size: tuple[int, int] = (OUT_W, OUT_H)) -> str:
    # Cropping a shot whose shape is far from the output's (a wide 16:9 shot in a 9:16 reel keeps
    # a third of it) loses too much, so such shots are shown whole over a blurred fill.
    out_aspect = size[0] / size[1]
    ratio = item.aspect / out_aspect
    return "fit_blur" if ratio > 2.2 or ratio < 1 / 2.2 else "cover"


def build(items: list[MediaItem], vibe_name: str, target_seconds: float, beats: list[float], bpm: float,
          edit: E.EditOptions | None = None, size: tuple[int, int] = (OUT_W, OUT_H),
          recipe_beats: list[int] | None = None, flash: bool = False,
          transition: str | None = None) -> Plan:
    """recipe_beats: a recipe's fixed slot lengths (in beats), one per clip, in the user's order."""
    edit = edit or E.EditOptions()
    vibe = VIBES[vibe_name]
    beat = 60 / bpm
    usable = [i for i in items if i.dropped is None]
    manual = edit.order == "manual"
    if manual:
        # The user's order: only the items they kept, in the order they arranged them.
        by_order = {i.order: i for i in usable}
        keep = [by_order[n] for n in dict.fromkeys(edit.manual_order) if n in by_order]
        for i in usable:
            if i not in keep:
                i.dropped = "left out by you"
        usable = keep

    # 1. Leave out shots that are clearly unusable (black, totally blurred), unless that leaves too few.
    if not manual:  # in "My order" the user chose every item, so nothing is dropped as weak or duplicate
        weak = [i for i in usable if i.score < 0.12]
        if len(usable) - len(weak) >= 3:
            for i in weak:
                i.dropped = "too dark or blurry"
            usable = [i for i in usable if i.dropped is None]
        usable = _dedupe(usable)
    if not usable:
        raise ValueError("No usable photos or videos were found.")

    # 2. How long can this material carry a reel? Photos hold ~3-4 s; videos up to 3 shots each.
    pattern = list(vibe.beats_per_shot)
    mean_shot = beat * sum(pattern) / len(pattern)
    photo_hold = 4.0 if vibe.transition == "fade" else 3.0
    capacity = sum(photo_hold if i.kind == "photo" else min(i.duration, 3 * max(mean_shot, 2.5)) for i in usable)
    natural = sum(2.6 if i.kind == "photo" else min(i.duration, 6) for i in usable)
    want = target_seconds if target_seconds > 0 else natural
    seconds = float(min(max(want, MIN_SECONDS), MAX_SECONDS, max(capacity, MIN_SECONDS)))

    # 3. Snap to the music: whole bars, and never past the end of the beat list.
    if beats:
        seconds = min(seconds, beats[-1])
    bars = max(2, round(seconds / beat / 4))
    if beats and bars * 4 * beat > beats[-1]:
        bars = max(2, int(beats[-1] / beat / 4))
    total_beats = bars * 4
    if recipe_beats:
        total_beats = sum(recipe_beats)

    # 4. Shot lengths in beats. If there is not enough material, stretch the pattern.
    def lengths(scale: int) -> list[int]:
        out, k = [], 0
        while sum(out) < total_beats:
            out.append(pattern[k % len(pattern)] * scale)
            k += 1
        out[-1] -= sum(out) - total_beats
        if out[-1] < 2 and len(out) > 1:
            out[-2] += out.pop()
        return out

    def slots_for(item: MediaItem, shot_s: float) -> int:
        if item.kind == "photo":
            return 1
        return max(1, min(3, int(item.duration // max(shot_s, 1.0))))

    scale = 1
    beat_lens = list(recipe_beats) if recipe_beats else lengths(scale)
    shot_s = beat * sum(beat_lens) / len(beat_lens)
    cap = sum(slots_for(i, shot_s) for i in usable)
    # Too few items for that many cuts: merge the shortest neighbouring shots (longer holds) so
    # every chosen item still appears and nothing repeats.
    while len(beat_lens) > max(cap, 1) and len(beat_lens) > 1:
        k = min(range(len(beat_lens) - 1), key=lambda j: beat_lens[j] + beat_lens[j + 1])
        beat_lens[k] += beat_lens.pop(k + 1)
    n = len(beat_lens)

    # 5. Choose which items fill the n slots, spread evenly through the story.
    ordered = usable if manual else _chronological(usable)
    if n < len(ordered):
        chosen, size = [], len(ordered) / n
        for k in range(n):
            bucket = ordered[int(k * size): int((k + 1) * size)] or [ordered[min(int(k * size), len(ordered) - 1)]]
            chosen.append(max(bucket, key=lambda i: i.score))
        for i in ordered:
            if i not in chosen:
                i.dropped = "not needed for this length"
        per_item = {id(i): 1 for i in chosen}
    else:
        chosen = ordered
        per_item = {id(i): 1 for i in chosen}
        extra = n - len(chosen)
        # Extra shots go to the best, longest videos.
        videos = sorted([i for i in chosen if i.kind == "video"], key=lambda i: -(i.score * min(i.duration, 20)))
        while extra > 0 and videos:
            grew = False
            for v in videos:
                if extra and per_item[id(v)] < slots_for(v, mean_shot * scale):
                    per_item[id(v)] += 1
                    extra -= 1
                    grew = True
            if not grew:
                break
        if extra > 0:  # still short: merge slots so nothing repeats
            while len(beat_lens) > sum(per_item.values()):
                i = min(range(len(beat_lens) - 1), key=lambda k: beat_lens[k] + beat_lens[k + 1])
                beat_lens[i] += beat_lens.pop(i + 1)
            n = len(beat_lens)

    # Strong opening for energetic reels: lead with the best shot.
    if vibe.name == "energetic" and len(chosen) > 2 and not manual:
        best = max(chosen, key=lambda i: i.score)
        chosen.remove(best)
        chosen.insert(0, best)

    # 6. Lay out the timeline.
    trans = transition if transition in ("cut", "fade") else vibe.transition
    fade = ({"chill": 0.4, "cinematic": 0.6}.get(vibe.name, 0.3) if trans == "fade" else 0.0)
    if trans == "fade":  # never longer than a third of the shortest shot
        fade = min(fade, min(beat_lens) * beat / 3)
    sequence: list[MediaItem] = []
    for it in chosen:
        sequence += [it] * per_item[id(it)]
    sequence = sequence[:n]
    shots: list[Shot] = []
    t = 0.0
    video_windows: dict[int, list[tuple[float, float]]] = {}
    for k, (it, nb) in enumerate(zip(sequence, beat_lens)):
        dur = nb * beat
        render_len = dur + (fade if k < len(beat_lens) - 1 else 0)
        shot = Shot(it, t, dur, framing=_framing(it, size), grade=E.apply(it.stats["grade"], edit.for_item(it.order)),
                    render_len=render_len, stabilize=edit.stabilize and it.kind == "video", size=size)
        if it.kind == "video":
            used = video_windows.setdefault(id(it), [])
            if render_len >= it.duration - 0.05:
                shot.src_start = 0.0
            else:
                win = best_windows(it, render_len, 1, avoid=used)
                shot.src_start = win[0][0]
                used.append(win[0])
        else:
            shot.motion = _photo_motion(it, k, vibe.name)
        shots.append(shot)
        t += dur
    # Same video twice in a row: play its moments in story order.
    i = 0
    while i < len(shots):
        j = i
        while j + 1 < len(shots) and shots[j + 1].item is shots[i].item:
            j += 1
        if j > i:
            starts = sorted(s.src_start for s in shots[i: j + 1])
            for s, st in zip(shots[i: j + 1], starts):
                s.src_start = st
        i = j + 1

    dropped = [i for i in items if i.dropped]
    notes = {
        "uploaded": len(items),
        "used": len({id(s.item) for s in shots}),
        "duplicates_removed": sum(1 for i in dropped if i.dropped.startswith("near-duplicate")),
        "weak_skipped": sum(1 for i in dropped if i.dropped == "too dark or blurry"),
        "brightened": sum(1 for s in shots if s.grade.brightened),
        "color_corrected": sum(1 for s in shots if s.grade.is_noticeable),
        "cuts": len(shots) - 1,
        "bpm": round(bpm, 1),
        "lighting": {k: sum(1 for s in shots if s.item.stats["grade"].light == k) for k in ("night", "golden", "morning", "day")},
        "left_out": sum(1 for i in dropped if i.dropped == "left out by you"),
        "order": edit.order,
        "look": edit.look,
        "light_style": edit.light,
    }
    notes["aspect"] = next((k for k, v in ASPECTS.items() if v == tuple(size)), "9:16")
    return Plan(shots, t, bpm, trans, fade, dropped, notes, size=tuple(size), flash=flash)


def _photo_motion(item: MediaItem, k: int, vibe: str) -> dict:
    """Ken Burns keyframes: zoom from z0 to z1 while the centre drifts toward the subject."""
    cx, cy = item.stats.get("center", (0.5, 0.5))
    if vibe == "energetic":
        z0, z1 = (1.14, 1.0) if k % 2 == 0 else (1.0, 1.1)  # punch-in / push
        ease = "out"
    elif vibe == "chill":
        z0, z1 = (1.0, 1.08) if k % 2 == 0 else (1.08, 1.0)
        ease = "inout"
    else:
        z0, z1 = (1.04, 1.14)
        ease = "inout"
    c0 = (0.5 + (cx - 0.5) * 0.3, 0.5 + (cy - 0.5) * 0.3)
    c1 = (cx, cy)
    if z0 > z1:
        c0, c1 = c1, c0
    return {"z0": z0, "z1": z1, "c0": c0, "c1": c1, "ease": ease}
