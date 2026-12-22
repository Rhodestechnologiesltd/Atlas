"""Recipes: 58 ready-made (50 + 8 seasonal) reel themes. Each one fixes the clip slots (lengths in beats), the music
style, the colour look, the cut style and an animated title. The user drops photos and videos into
the slots in order (or lets the app auto-fill them) and the reel is cut exactly to the recipe."""
from __future__ import annotations

import hashlib
from dataclasses import asdict, dataclass

from .music import VIBES

# Slot rhythms in beats. They are cycled to the recipe's clip count; the last slot is held longer.
PATTERNS = {
    "punchy": [2, 2, 1, 1, 2],
    "drop": [4, 2, 2, 1, 1, 1, 1],
    "steady": [4],
    "glide": [4, 6],
    "build": [4, 4, 2, 2, 1, 1],
    "story": [8, 4, 4],
    "flicker": [1, 1, 2],
    "waltz": [3, 3, 6],
}

CATEGORIES = ["Trending", "Seasonal", "Travel", "Love", "Birthday", "Party", "Cinematic", "Retro", "Friends",
              "Fitness", "Food", "Kids", "Wedding", "Nature", "City"]


@dataclass
class Recipe:
    id: str
    name: str
    category: str
    vibe: str
    clips: int
    beats: list[int]
    seconds: float
    bpm: float
    title: str
    title_style: dict
    look: str
    transition: str  # cut | fade | flash
    pro: bool
    palette: list[str]  # two colours for the app's animated card
    uses: int  # popularity shown on the card
    blurb: str

    def public(self) -> dict:
        return asdict(self)


# name, category, vibe, pattern, clips, title, sub, title kind, colour, accent, look, transition, pro, palette, blurb
_DATA = [
    ("Island Hopper", "Travel", "energetic", "punchy", 8, "Island", "hopper", "stack", "#FFFFFF", "#F4C95D", "vivid", "cut", False, ["#0E7C86", "#F4C95D"], "Turquoise water, quick hops between your best views."),
    ("Passport Stamps", "Travel", "energetic", "drop", 10, "Out of office", "", "slam", "#FFFFFF", "#22D3C5", "vivid", "flash", False, ["#1D3557", "#E9C46A"], "A countdown of places, a stamp on every beat."),
    ("Slow Travel", "Travel", "cinematic", "story", 5, "Somewhere slow", "a travel diary", "retro", "#FFF6E5", "#B8862B", "film", "fade", True, ["#5B4636", "#E6C79C"], "Long, wide shots and a film finish."),
    ("Road Trip", "Travel", "energetic", "build", 9, "Road trip", "windows down", "stack", "#FFFFFF", "#FFB703", "warm", "cut", False, ["#E76F51", "#FFB703"], "Starts calm, speeds up with the music."),
    ("Wanderlust", "Travel", "chill", "glide", 6, "Wanderlust", "", "script", "#FFFFFF", "#9BF6FF", "cool", "fade", False, ["#355070", "#9BF6FF"], "Dreamy fades for wide landscapes."),
    ("Golden Hour Love", "Love", "chill", "glide", 5, "love, always", "est. 2026", "script", "#FFFFFF", "#F4C95D", "warm", "fade", False, ["#9C4F2F", "#F6C28B"], "Soft fades in warm evening light."),
    ("Us, Lately", "Love", "chill", "steady", 6, "us, lately", "", "script", "#FFF1F2", "#FB7185", "warm", "fade", False, ["#7A2E3A", "#FDA4AF"], "Little moments, one every bar."),
    ("Anniversary Film", "Love", "cinematic", "story", 6, "Our story", "chapter two", "retro", "#FFF6E5", "#C9A227", "film", "fade", True, ["#3D2C2E", "#E7C9A9"], "A slow, filmic look back."),
    ("Heartbeat", "Love", "energetic", "flicker", 12, "Heartbeat", "", "outline", "#FFFFFF", "#FB7185", "vivid", "flash", True, ["#9D174D", "#FDA4AF"], "Fast cuts that pulse like a heartbeat."),
    ("Happy Birthday", "Birthday", "energetic", "punchy", 8, "Happy birthday", "", "slam", "#FFFFFF", "#F4C95D", "vivid", "flash", False, ["#7C3AED", "#F59E0B"], "Big title, confetti energy."),
    ("Another Lap", "Birthday", "energetic", "drop", 10, "Level up", "another lap around the sun", "stack", "#FFFFFF", "#22D3C5", "vivid", "cut", False, ["#0F766E", "#FDE68A"], "For the big numbers."),
    ("Then & Now", "Birthday", "cinematic", "build", 8, "Then & now", "", "retro", "#FFF6E5", "#E0A526", "film", "fade", True, ["#4B3F72", "#F2CC8F"], "Old photos into new ones."),
    ("Party Starter", "Party", "energetic", "drop", 12, "Last night", "", "slam", "#FFFFFF", "#F472B6", "neon", "flash", False, ["#581C87", "#F472B6"], "Neon colours, cuts on every kick."),
    ("Afterparty", "Party", "energetic", "flicker", 12, "Afterparty", "", "outline", "#FFFFFF", "#22D3C5", "neon", "flash", True, ["#111827", "#22D3C5"], "Strobe-fast for night shots."),
    ("Weekend Mode", "Party", "energetic", "punchy", 9, "Weekend mode", "on", "stack", "#FFFFFF", "#FACC15", "vivid", "cut", False, ["#1E3A8A", "#FACC15"], "Friday to Sunday in thirty seconds."),
    ("Deep Blue", "Cinematic", "cinematic", "story", 6, "Deep blue", "", "outline", "#CFFAF4", "#22D3C5", "cool", "fade", True, ["#082F49", "#22D3C5"], "Underwater and ocean shots, slow and wide."),
    ("Epic Trailer", "Cinematic", "cinematic", "build", 8, "This summer", "", "slam", "#FFFFFF", "#F4C95D", "film", "flash", True, ["#111111", "#F4C95D"], "Builds like a movie trailer."),
    ("Wide Open", "Cinematic", "cinematic", "glide", 5, "Wide open", "", "minimal", "#FFFFFF", "#9BF6FF", "cool", "fade", False, ["#1F2937", "#93C5FD"], "Landscapes with room to breathe."),
    ("Noir", "Cinematic", "cinematic", "story", 6, "Noir", "", "retro", "#FFFFFF", "#A3A3A3", "bw", "fade", True, ["#0A0A0A", "#D4D4D4"], "Black and white, slow and moody."),
    ("Retro Tape 1998", "Retro", "chill", "steady", 7, "1998", "summer tapes", "stack", "#FCE7A1", "#FFFFFF", "film", "cut", False, ["#7C5C3B", "#FCE7A1"], "Faded colour, like a camcorder."),
    ("Polaroid Days", "Retro", "chill", "glide", 6, "Polaroid days", "", "retro", "#FFF6E5", "#E9C46A", "film", "fade", False, ["#6B4F3A", "#F4E3C1"], "Warm, faded, nostalgic."),
    ("Disco Fever", "Retro", "energetic", "punchy", 10, "Disco fever", "", "outline", "#FFFFFF", "#F472B6", "neon", "flash", True, ["#701A75", "#FDE047"], "Mirror-ball colours."),
    ("VHS Summer", "Retro", "energetic", "flicker", 12, "Summer '99", "", "slam", "#FDE68A", "#F472B6", "film", "flash", False, ["#9A3412", "#FDE68A"], "Fast and fuzzy, like old tape."),
    ("The Boys Trip", "Friends", "energetic", "drop", 10, "The boys", "trip edition", "stack", "#FFFFFF", "#F4C95D", "vivid", "cut", True, ["#1F2937", "#F4C95D"], "For the group chat."),
    ("Squad Goals", "Friends", "energetic", "punchy", 9, "Squad", "", "slam", "#FFFFFF", "#22D3C5", "vivid", "flash", False, ["#0F172A", "#22D3C5"], "Everyone gets a beat."),
    ("Good Times", "Friends", "chill", "steady", 8, "good times", "", "script", "#FFFFFF", "#FACC15", "warm", "fade", False, ["#92400E", "#FDE68A"], "Easy-going memories."),
    ("Girls Night", "Friends", "energetic", "punchy", 9, "Girls night", "", "script", "#FFFFFF", "#F9A8D4", "vivid", "flash", False, ["#831843", "#F9A8D4"], "Glam and glitter, cut to the beat."),
    ("Beat Drop", "Fitness", "energetic", "drop", 12, "3 2 1", "go", "slam", "#22D3C5", "#FFFFFF", "vivid", "flash", False, ["#0F172A", "#22D3C5"], "Countdown, then cuts on every hit."),
    ("Gym Grind", "Fitness", "energetic", "flicker", 12, "No days off", "", "slam", "#FFFFFF", "#EF4444", "bw", "flash", True, ["#111827", "#EF4444"], "Hard cuts, gritty black and white."),
    ("Run Club", "Fitness", "energetic", "build", 9, "Run club", "", "stack", "#FFFFFF", "#A3E635", "vivid", "cut", False, ["#14532D", "#A3E635"], "Speeds up like a sprint finish."),
    ("Yoga Flow", "Fitness", "chill", "glide", 5, "Breathe", "", "script", "#FFFFFF", "#99F6E4", "cool", "fade", False, ["#134E4A", "#99F6E4"], "Calm, slow fades."),
    ("Tasty", "Food", "energetic", "punchy", 8, "Tasty", "", "slam", "#FFFFFF", "#F59E0B", "warm", "cut", False, ["#7C2D12", "#FBBF24"], "Close-ups, quick bites."),
    ("Sunday Brunch", "Food", "chill", "steady", 6, "Sunday brunch", "", "script", "#FFFFFF", "#FDE68A", "warm", "fade", False, ["#A16207", "#FEF3C7"], "Slow mornings, warm light."),
    ("Street Food", "Food", "energetic", "drop", 10, "Street food", "tour", "stack", "#FFFFFF", "#F97316", "vivid", "flash", True, ["#431407", "#F97316"], "Busy, loud and colourful."),
    ("Little Explorer", "Kids", "chill", "steady", 7, "Little explorer", "", "script", "#FFFFFF", "#FDE68A", "warm", "fade", False, ["#0369A1", "#FDE68A"], "Gentle and sweet for little ones."),
    ("First Steps", "Kids", "chill", "glide", 6, "First steps", "", "script", "#FFFFFF", "#F9A8D4", "warm", "fade", False, ["#9D174D", "#FBCFE8"], "Milestones, softly."),
    ("Playtime", "Kids", "energetic", "punchy", 9, "Playtime", "", "slam", "#FFFFFF", "#FACC15", "vivid", "cut", False, ["#1D4ED8", "#FACC15"], "Bright colours, bouncy cuts."),
    ("Growing Up", "Kids", "cinematic", "story", 6, "Growing up", "", "retro", "#FFF6E5", "#E0A526", "film", "fade", True, ["#3F3F46", "#E7C9A9"], "Years in a minute."),
    ("Just Married", "Wedding", "cinematic", "story", 6, "Just married", "", "script", "#FFFFFF", "#F4C95D", "warm", "fade", True, ["#3D2C2E", "#F4E3C1"], "Elegant and slow."),
    ("The Big Day", "Wedding", "chill", "waltz", 6, "The big day", "", "retro", "#FFF6E5", "#C9A227", "film", "fade", False, ["#57534E", "#E7E5E4"], "A waltz rhythm for the first dance."),
    ("Save the Date", "Wedding", "energetic", "punchy", 8, "Save the date", "", "minimal", "#FFFFFF", "#F4C95D", "warm", "flash", False, ["#78350F", "#FDE68A"], "Upbeat and short, for invitations."),
    ("Into the Wild", "Nature", "cinematic", "glide", 5, "Into the wild", "", "outline", "#FFFFFF", "#A3E635", "vivid", "fade", False, ["#14532D", "#BEF264"], "Forests, mountains and big skies."),
    ("Ocean Air", "Nature", "chill", "glide", 6, "Ocean air", "", "script", "#FFFFFF", "#7DD3FC", "cool", "fade", False, ["#0C4A6E", "#7DD3FC"], "Waves and wind."),
    ("Sunset Chaser", "Nature", "chill", "steady", 6, "Sunset chaser", "", "retro", "#FFF6E5", "#FB923C", "warm", "fade", False, ["#9A3412", "#FDBA74"], "Every sunset you caught."),
    ("Summit", "Nature", "energetic", "build", 8, "Summit", "", "slam", "#FFFFFF", "#22D3C5", "vivid", "cut", True, ["#1E293B", "#22D3C5"], "Climb, climb, view."),
    ("City Lights", "City", "energetic", "drop", 10, "City lights", "", "outline", "#FFFFFF", "#F472B6", "neon", "flash", False, ["#1E1B4B", "#F472B6"], "Night streets and neon."),
    ("Concrete", "City", "energetic", "punchy", 9, "Concrete", "", "slam", "#FFFFFF", "#A3A3A3", "bw", "cut", True, ["#171717", "#E5E5E5"], "Sharp black and white architecture."),
    ("Metro Walk", "City", "chill", "steady", 7, "Metro walk", "", "minimal", "#FFFFFF", "#22D3C5", "cool", "fade", False, ["#0F172A", "#67E8F9"], "A calm walk through town."),
    ("Year in Review", "Trending", "energetic", "drop", 12, "2026", "my year", "stack", "#FFFFFF", "#F4C95D", "vivid", "flash", False, ["#0B3B3A", "#F4C95D"], "Your year, twelve moments at a time."),
    ("Photo Dump", "Trending", "energetic", "flicker", 12, "Photo dump", "", "minimal", "#FFFFFF", "#22D3C5", "none", "cut", False, ["#134E4A", "#5EEAD4"], "Lots of photos, lightning fast."),
    # Seasonal: refreshed through the year (see the launch plan); new ones go at the top of this block.
    ("Festival of Lights", "Seasonal", "energetic", "build", 9, "Happy Diwali", "", "script", "#FFF6E5", "#F4C95D", "warm", "flash", False, ["#7C2D12", "#F4C95D"], "Diyas, sparkle and family, cut to a festive beat."),
    ("Eid Mubarak", "Seasonal", "cinematic", "glide", 6, "Eid Mubarak", "", "script", "#FFFFFF", "#7CF5E9", "warm", "fade", False, ["#134E4A", "#F4C95D"], "Gentle fades for a day of family and feasts."),
    ("Christmas Morning", "Seasonal", "chill", "steady", 8, "Merry Christmas", "", "retro", "#FFF6E5", "#E11D48", "warm", "fade", False, ["#14532D", "#DC2626"], "Cosy, warm and a little nostalgic."),
    ("New Year Countdown", "Seasonal", "energetic", "drop", 10, "Hello 2027", "", "slam", "#FFFFFF", "#F4C95D", "vivid", "flash", False, ["#0F172A", "#F4C95D"], "Ten moments, a countdown and a big drop."),
    ("Valentine's Day", "Seasonal", "chill", "waltz", 6, "Be mine", "", "script", "#FFF1F2", "#FB7185", "warm", "fade", True, ["#9D174D", "#FDA4AF"], "Soft and romantic, made for two."),
    ("Holi Colours", "Seasonal", "energetic", "punchy", 10, "Happy Holi", "", "stack", "#FFFFFF", "#F472B6", "vivid", "flash", False, ["#DB2777", "#FACC15"], "Bursts of colour on every beat."),
    ("Graduation Day", "Seasonal", "cinematic", "build", 8, "Class of 2027", "we did it", "stack", "#FFFFFF", "#F4C95D", "film", "cut", False, ["#1E3A8A", "#F4C95D"], "From first day to caps in the air."),
    ("Back to School", "Seasonal", "energetic", "punchy", 8, "Back to school", "", "outline", "#FFFFFF", "#22D3C5", "vivid", "cut", False, ["#0E7490", "#FDE68A"], "First-day photos, cut fast and bright."),
]


def _beats(pattern: str, clips: int) -> list[int]:
    p = PATTERNS[pattern]
    out = [p[k % len(p)] for k in range(clips)]
    out[-1] = max(out[-1], 4)  # end on a held shot
    return out


def _uses(name: str) -> int:
    h = int(hashlib.md5(name.encode()).hexdigest()[:6], 16)
    return 2_000 + h % 140_000


def _slug(name: str) -> str:
    return "".join(c if c.isalnum() else "-" for c in name.lower()).strip("-").replace("--", "-")


RECIPES: dict[str, Recipe] = {}
for (name, cat, vibe, pattern, clips, title, sub, kind, color, accent, look, transition, pro, palette, blurb) in _DATA:
    beats = _beats(pattern, clips)
    bpm = VIBES[vibe].bpm
    RECIPES[_slug(name)] = Recipe(
        id=_slug(name), name=name, category=cat, vibe=vibe, clips=clips, beats=beats,
        seconds=round(sum(beats) * 60 / bpm, 2), bpm=bpm, title=title,
        title_style={"kind": kind, "color": color, "accent": accent, "sub": sub},
        look=look, transition=transition, pro=pro, palette=palette, uses=_uses(name), blurb=blurb)

assert len(RECIPES) == 58, len(RECIPES)


def fit_beats(recipe: Recipe, n_items: int) -> list[int]:
    """Slot lengths for the files actually given: fewer files than slots merges neighbouring
    slots (so every file still appears once); more files than slots adds slots in the same rhythm."""
    beats = list(recipe.beats)
    if n_items > len(beats):
        extra = [b for b in beats[:-1]] or [2]
        k = 0
        while len(beats) < n_items:
            beats.insert(len(beats) - 1, extra[k % len(extra)])
            k += 1
    while len(beats) > max(n_items, 1):
        j = min(range(len(beats) - 1), key=lambda i: beats[i] + beats[i + 1])
        beats[j] += beats.pop(j + 1)
    return beats
