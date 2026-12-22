"""User choices on top of the automatic edit: light style, looks, fine-tune sliders, order, video options."""
from __future__ import annotations

from dataclasses import dataclass, field, replace

from .analyze import Grade

LIGHT_STYLES = ("auto", "natural", "bright", "moody")
LOOKS = ("none", "vivid", "warm", "cool", "film", "bw", "neon")


@dataclass
class EditOptions:
    light: str = "auto"  # auto = time-of-day aware correction; natural = leave light and colour as shot
    look: str = "none"
    brightness: float = 0.0  # -1..1
    contrast: float = 0.0
    saturation: float = 0.0
    warmth: float = 0.0
    denoise: bool = True  # clean up grain in night shots
    stabilize: bool = False  # steady shaky video
    order: str = "smart"  # smart = by time, best shot first (Energetic); manual = the user's order
    manual_order: list[int] = field(default_factory=list)  # upload indices, in the user's order; others are left out
    # Per-photo/video tweaks, keyed by upload index: light, brightness, contrast, saturation, warmth.
    per_item: dict[int, dict] = field(default_factory=dict)

    @classmethod
    def from_dict(cls, d: dict | None) -> "EditOptions":
        d = d or {}
        o = cls()
        for k in ("brightness", "contrast", "saturation", "warmth"):
            if k in d:
                setattr(o, k, max(-1.0, min(1.0, float(d[k]))))
        if d.get("light") in LIGHT_STYLES:
            o.light = d["light"]
        if d.get("look") in LOOKS:
            o.look = d["look"]
        for k in ("denoise", "stabilize"):
            if k in d:
                setattr(o, k, bool(d[k]))
        if d.get("order") in ("smart", "manual"):
            o.order = d["order"]
        if isinstance(d.get("manual_order"), list):
            o.manual_order = [int(i) for i in d["manual_order"]][:200]
        if isinstance(d.get("per_item"), dict):
            for k, v in list(d["per_item"].items())[:200]:
                if not isinstance(v, dict):
                    continue
                item = {f: max(-1.0, min(1.0, float(v[f]))) for f in ("brightness", "contrast", "saturation", "warmth")
                        if f in v}
                if v.get("light") in LIGHT_STYLES:
                    item["light"] = v["light"]
                if item:
                    o.per_item[int(k)] = item
        if o.order == "manual" and not o.manual_order:
            o.order = "smart"
        return o

    def to_dict(self) -> dict:
        d = {k: getattr(self, k) for k in self.__dataclass_fields__}
        d["per_item"] = {str(k): v for k, v in self.per_item.items()}
        return d

    def for_item(self, index: int) -> "EditOptions":
        """The options for one item: its own light style, and its sliders added to the reel's."""
        own = self.per_item.get(index)
        if not own:
            return self
        o = replace(self, per_item={})
        if "light" in own:
            o.light = own["light"]
        for f in ("brightness", "contrast", "saturation", "warmth"):
            setattr(o, f, max(-1.0, min(1.0, getattr(o, f) + own.get(f, 0.0))))
        return o


def _mul(a: tuple, b: tuple) -> tuple:
    return tuple(round(x * y, 3) for x, y in zip(a, b))


def apply(auto: Grade, o: EditOptions) -> Grade:
    """Combine the automatic grade with the user's light style, look and sliders."""
    g = replace(auto)
    if o.light == "natural":
        g = Grade(light=auto.light, denoise=auto.denoise)
    elif o.light == "bright":
        g.gamma = round(max(g.gamma, 1.0) * 1.12, 3)
        g.contrast = round(g.contrast * 1.02, 3)
    elif o.light == "moody":
        g.gamma = round(g.gamma * 0.9, 3)
        g.contrast = round(g.contrast * 1.1, 3)
        g.saturation = round(g.saturation * 0.92, 3)
    if not o.denoise:
        g.denoise = 0.0

    look = {
        "vivid": dict(sat=1.25, con=1.06),
        "warm": dict(gains=(1.06, 1.0, 0.92), sat=1.05),
        "cool": dict(gains=(0.94, 1.0, 1.07)),
        "film": dict(sat=0.85, con=0.92, gains=(1.03, 1.0, 0.95), lift=0.05),
        "bw": dict(sat=0.0, con=1.12),
        "neon": dict(gains=(1.02, 0.95, 1.10), sat=1.2, con=1.08),
    }.get(o.look, {})
    g.saturation = round(g.saturation * look.get("sat", 1.0), 3)
    g.contrast = round(g.contrast * look.get("con", 1.0), 3)
    g.gains = _mul(g.gains, look.get("gains", (1.0, 1.0, 1.0)))
    g.lift = look.get("lift", 0.0)

    # Fine-tune sliders, -1..1 each.
    g.gamma = round(g.gamma * (1 + 0.35 * o.brightness), 3)
    g.contrast = round(g.contrast * (1 + 0.25 * o.contrast), 3)
    g.saturation = round(max(0.0, g.saturation * (1 + 0.5 * o.saturation)), 3)
    w = 0.08 * o.warmth
    g.gains = _mul(g.gains, (1 + w, 1.0, 1 - w))
    return g
