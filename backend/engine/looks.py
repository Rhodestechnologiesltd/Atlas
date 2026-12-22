"""AI looks: 112 styles (44 men, 44 women, 24 kids; the last ones in each list are seasonal). The user picks one and adds a selfie.

Each look has a prompt for an image model that keeps the person's face (see aigen.py) and a
local effect used when no model is configured, so the feature always works."""
from __future__ import annotations

from dataclasses import asdict, dataclass

KEEP = ("Keep the person's face, identity, facial features, skin tone and expression exactly the same "
        "as in the photo. Photorealistic face, natural proportions.")


@dataclass
class Look:
    id: str
    name: str
    group: str  # men | women | kids
    scene: str  # what the picture becomes (goes into the prompt)
    effect: str  # local fallback effect (stylize.py)
    palette: list[str]
    pro: bool
    new: bool
    prompt: str = ""

    def public(self) -> dict:
        d = asdict(self)
        d.pop("prompt")
        return d


# name, scene description, local effect, palette, pro, new
MEN = [
    ("Royal portrait", "a regal oil painting portrait of a king in a velvet robe with a gold frame", "royal", ["#5B1A1A", "#E9B949"], False, True),
    ("Neon city", "standing in a rainy cyberpunk city street at night lit by pink and cyan neon signs", "neon_city", ["#3B0A45", "#22D3EE"], False, False),
    ("Space explorer", "an astronaut in a white spacesuit with the helmet off, floating in space with a colourful nebula behind", "space", ["#1E1B4B", "#A78BFA"], True, False),
    ("Golden hour hero", "a cinematic portrait at golden hour with the sun behind, warm rim light and lens flare", "golden", ["#7C2D12", "#FDBA74"], False, False),
    ("Film noir", "a 1940s film noir detective in a fedora and trench coat, black and white, dramatic shadows", "noir", ["#0A0A0A", "#D4D4D4"], False, False),
    ("70s film", "a 1970s photograph with warm faded colours, film grain and a wide collar shirt", "film70", ["#7C5C3B", "#FCE7A1"], False, False),
    ("Pop art", "a pop art print in four bright colour panels, halftone dots", "popart", ["#DB2777", "#FACC15"], False, False),
    ("Medieval knight", "a medieval knight in polished plate armour in a castle courtyard", "royal", ["#334155", "#CBD5E1"], True, True),
    ("Samurai", "a samurai in traditional armour among falling cherry blossoms", "sakura", ["#7F1D1D", "#FBCFE8"], True, False),
    ("Viking warrior", "a viking warrior with fur cloak and braided beard on a snowy fjord", "snow", ["#1E293B", "#E2E8F0"], True, False),
    ("Cyberpunk", "a cyberpunk character with glowing implants and a neon jacket", "neon_city", ["#4C1D95", "#22D3EE"], True, False),
    ("City hero", "an original superhero in a sleek suit standing on a rooftop above a city at dusk", "golden", ["#1E3A8A", "#EF4444"], True, False),
    ("Cowboy", "a cowboy in a wide-brim hat in a desert at sunset", "desert", ["#78350F", "#FCD34D"], False, False),
    ("Pirate captain", "a pirate captain on the deck of a ship in a stormy sea", "royal", ["#1C1917", "#D6A35C"], False, False),
    ("Pharaoh", "an ancient Egyptian pharaoh with gold headdress in front of pyramids", "desert", ["#713F12", "#FDE047"], True, False),
    ("Marble statue", "a classical white marble statue in a museum", "marble", ["#57534E", "#F5F5F4"], False, False),
    ("Renaissance", "a Renaissance oil painting with soft chiaroscuro light", "royal", ["#3F2E1E", "#E7C9A9"], False, False),
    ("Comic book", "a bold comic book illustration with ink lines and flat colours", "comic", ["#1D4ED8", "#FDE047"], False, False),
    ("Anime hero", "an anime character illustration with clean lines and soft cel shading", "cartoon", ["#BE185D", "#93C5FD"], False, True),
    ("3D cartoon", "a cute 3D animated movie character with big expressive eyes", "cartoon", ["#0369A1", "#FDE68A"], True, False),
    ("Clay figure", "a handmade clay stop-motion figure", "cartoon", ["#9A3412", "#FED7AA"], True, False),
    ("Watercolour", "a loose watercolour painting on textured paper", "watercolor", ["#0E7490", "#FDE68A"], False, False),
    ("Pencil sketch", "a detailed graphite pencil sketch on paper", "sketch", ["#404040", "#F5F5F4"], False, False),
    ("Oil painting", "a thick impasto oil painting with visible brush strokes", "royal", ["#7C2D12", "#FDE68A"], False, False),
    ("Executive headshot", "a professional corporate headshot in a navy suit, soft studio lighting, grey backdrop", "studio", ["#1F2937", "#9CA3AF"], False, False),
    ("Studio black & white", "a high-end black and white studio portrait with dramatic lighting", "noir", ["#111111", "#E5E5E5"], False, False),
    ("Rock star", "a rock star on stage with a guitar, smoke and spotlights", "neon_city", ["#7F1D1D", "#F97316"], False, False),
    ("DJ", "a DJ at a club behind the decks with laser lights", "neon_city", ["#312E81", "#22D3EE"], False, False),
    ("Chef", "a chef in whites in a busy restaurant kitchen", "studio", ["#0F172A", "#F8FAFC"], False, False),
    ("Pilot", "an airline pilot in uniform in front of a jet at sunrise", "golden", ["#0C4A6E", "#FDBA74"], False, False),
    ("Racing driver", "a racing driver in a fire suit next to a race car", "golden", ["#991B1B", "#F8FAFC"], True, False),
    ("Footballer", "a football player in a stadium under floodlights", "golden", ["#14532D", "#F8FAFC"], False, False),
    ("Boxer", "a boxer in the ring under a spotlight, sweat and smoke", "noir", ["#450A0A", "#F87171"], True, False),
    ("Mountaineer", "a mountaineer on a snowy summit above the clouds", "snow", ["#0F172A", "#BAE6FD"], False, False),
    ("Surfer", "a surfer on a tropical beach at sunset holding a surfboard", "beach", ["#0E7490", "#FDBA74"], False, False),
    ("Safari explorer", "a safari explorer in the savanna with acacia trees", "desert", ["#713F12", "#FCD34D"], False, False),
    ("Steampunk inventor", "a steampunk inventor with brass goggles in a workshop", "royal", ["#44403C", "#D6A35C"], True, False),
    ("Wizard", "an original wizard in a starry robe holding a glowing staff in an enchanted forest", "forest", ["#1E1B4B", "#A78BFA"], True, True),
    ("Desert nomad", "a desert nomad in flowing robes among sand dunes", "desert", ["#78350F", "#FDE68A"], False, False),
    ("1920s gentleman", "a 1920s gentleman in a three-piece suit in an art deco ballroom", "film70", ["#1C1917", "#D6A35C"], False, False),
    # seasonal
    ("Diwali festive", "wearing an elegant embroidered kurta at a Diwali celebration with glowing diyas and string lights", "golden", ["#7C2D12", "#F4C95D"], False, True),
    ("Eid festive", "wearing a crisp traditional thobe or sherwani at an Eid celebration with lanterns and warm evening light", "golden", ["#134E4A", "#F4C95D"], False, True),
    ("Christmas cosy", "in a cosy knitted sweater by a decorated Christmas tree with warm fairy lights", "golden", ["#14532D", "#DC2626"], False, True),
    ("Graduation", "a graduate in a cap and gown holding a diploma on a sunny university campus", "golden", ["#1E3A8A", "#F4C95D"], False, True),
]
WOMEN = [
    ("Royal queen", "a regal oil painting portrait of a queen with a jewelled crown and gold frame", "royal", ["#5B1A1A", "#E9B949"], False, True),
    ("Elven forest", "an original elf in a glowing enchanted forest with fireflies", "forest", ["#14532D", "#A7F3D0"], True, True),
    ("1950s Hollywood", "a 1950s Hollywood glamour portrait with soft lighting and pearls", "noir", ["#111111", "#F5F5F4"], False, False),
    ("Bollywood star", "a Bollywood film star in a richly embroidered outfit under warm stage lights", "golden", ["#9D174D", "#FDE047"], True, False),
    ("Fashion editorial", "a high-fashion magazine editorial photo with bold styling", "studio", ["#111827", "#F9A8D4"], False, False),
    ("Cyberpunk", "a cyberpunk heroine with neon hair in a rainy neon city", "neon_city", ["#4C1D95", "#22D3EE"], True, False),
    ("Astronaut", "an astronaut in a white spacesuit with the helmet off, a nebula behind", "space", ["#1E1B4B", "#A78BFA"], True, False),
    ("Mermaid", "a mermaid on a rock in a turquoise lagoon", "underwater", ["#0E7490", "#99F6E4"], True, False),
    ("Fairy", "a fairy with delicate wings in a flower meadow at dusk", "forest", ["#831843", "#FBCFE8"], False, False),
    ("Warrior princess", "a warrior princess in ornate armour on a cliff at sunset", "golden", ["#7C2D12", "#FDBA74"], True, False),
    ("Greek goddess", "a Greek goddess in a white draped gown among marble columns", "marble", ["#57534E", "#F5F5F4"], False, False),
    ("Renaissance", "a Renaissance oil painting with soft chiaroscuro light", "royal", ["#3F2E1E", "#E7C9A9"], False, False),
    ("Watercolour", "a loose watercolour painting on textured paper", "watercolor", ["#0E7490", "#FBCFE8"], False, False),
    ("Oil painting", "a thick impasto oil painting with visible brush strokes", "royal", ["#7C2D12", "#FDE68A"], False, False),
    ("Pop art", "a pop art print in four bright colour panels", "popart", ["#DB2777", "#FACC15"], False, False),
    ("Anime heroine", "an anime character illustration with clean lines and soft cel shading", "cartoon", ["#BE185D", "#93C5FD"], False, True),
    ("3D cartoon", "a cute 3D animated movie character with big expressive eyes", "cartoon", ["#0369A1", "#FDE68A"], True, False),
    ("Clay figure", "a handmade clay stop-motion figure", "cartoon", ["#9A3412", "#FED7AA"], True, False),
    ("Executive headshot", "a professional corporate headshot, soft studio lighting, neutral backdrop", "studio", ["#1F2937", "#9CA3AF"], False, False),
    ("Studio black & white", "a high-end black and white studio portrait", "noir", ["#111111", "#E5E5E5"], False, False),
    ("Boho beach", "a boho portrait on a beach at sunset with flowers in her hair", "beach", ["#9A3412", "#FDE68A"], False, False),
    ("Golden hour", "a dreamy portrait at golden hour with warm backlight", "golden", ["#7C2D12", "#FDBA74"], False, False),
    ("Paris café", "sitting at a Paris café terrace with the Eiffel Tower softly blurred behind", "film70", ["#44403C", "#FDE68A"], False, False),
    ("Cherry blossom", "under cherry blossom trees in Kyoto in spring", "sakura", ["#831843", "#FBCFE8"], False, False),
    ("Desert queen", "an ancient Egyptian queen with gold jewellery in front of pyramids", "desert", ["#713F12", "#FDE047"], True, False),
    ("1920s flapper", "a 1920s flapper with a headband and pearls in an art deco ballroom", "film70", ["#1C1917", "#D6A35C"], False, False),
    ("70s disco", "a 1970s disco queen under a mirror ball with glitter", "neon_city", ["#701A75", "#FDE047"], False, False),
    ("90s film", "a 1990s film photo with flash, warm colours and a date stamp feel", "film70", ["#7C5C3B", "#FCE7A1"], False, False),
    ("Ballerina", "a ballerina on a theatre stage under a spotlight", "studio", ["#1F2937", "#FBCFE8"], False, False),
    ("Rock star", "a rock star on stage with a guitar, smoke and spotlights", "neon_city", ["#7F1D1D", "#F97316"], False, False),
    ("DJ", "a DJ at a festival behind the decks with laser lights", "neon_city", ["#312E81", "#22D3EE"], False, False),
    ("Chef", "a chef in whites in a bright restaurant kitchen", "studio", ["#0F172A", "#F8FAFC"], False, False),
    ("Pilot", "an airline pilot in uniform in front of a jet at sunrise", "golden", ["#0C4A6E", "#FDBA74"], False, False),
    ("Yoga sunrise", "doing yoga on a cliff above the ocean at sunrise", "beach", ["#0E7490", "#FDBA74"], False, False),
    ("Winter snow", "in a cosy knit scarf in falling snow", "snow", ["#0F172A", "#E0F2FE"], False, False),
    ("Autumn forest", "in an autumn forest with golden leaves falling", "forest", ["#7C2D12", "#FCD34D"], False, False),
    ("Neon city", "in a rainy city street at night lit by neon signs", "neon_city", ["#3B0A45", "#22D3EE"], False, False),
    ("Space", "floating among stars and a colourful nebula", "space", ["#1E1B4B", "#A78BFA"], False, False),
    ("Comic heroine", "a bold comic book illustration with ink lines and flat colours", "comic", ["#1D4ED8", "#FDE047"], False, False),
    ("Film noir", "a 1940s film noir portrait, black and white, dramatic shadows", "noir", ["#0A0A0A", "#D4D4D4"], False, False),
    # seasonal
    ("Diwali festive", "wearing an elegant silk saree or lehenga with gold jewellery at a Diwali celebration with glowing diyas", "golden", ["#7C2D12", "#F4C95D"], False, True),
    ("Eid festive", "wearing an elegant embroidered abaya or kaftan at an Eid celebration with lanterns and warm evening light", "golden", ["#134E4A", "#F4C95D"], False, True),
    ("Christmas cosy", "in a cosy knitted sweater by a decorated Christmas tree with warm fairy lights", "golden", ["#14532D", "#DC2626"], False, True),
    ("Valentine glow", "a romantic portrait with soft pink light, rose petals and a dreamy bokeh background", "golden", ["#9D174D", "#FDA4AF"], True, True),
]
KIDS = [
    ("Little astronaut", "a little astronaut in a spacesuit floating among planets and stars", "space", ["#1E1B4B", "#A78BFA"], False, True),
    ("Little superhero", "a kid superhero with an original cape and mask flying over a city", "golden", ["#1E3A8A", "#EF4444"], False, False),
    ("Pirate", "a little pirate with a hat and treasure map on a ship", "royal", ["#1C1917", "#D6A35C"], False, False),
    ("Fairy tale", "a fairy-tale prince or princess in a magical castle garden", "forest", ["#831843", "#FBCFE8"], False, False),
    ("Little knight", "a little knight with a wooden shield in a castle courtyard", "royal", ["#334155", "#CBD5E1"], False, False),
    ("Dino explorer", "a young explorer with friendly dinosaurs in a jungle", "forest", ["#14532D", "#BEF264"], True, False),
    ("Under the sea", "swimming with colourful fish and turtles in a coral reef", "underwater", ["#0E7490", "#99F6E4"], False, False),
    ("Jungle safari", "on a jungle safari with friendly animals", "forest", ["#14532D", "#FDE68A"], False, False),
    ("Wizard school", "a young wizard with a wand and a book of spells in a magical library", "forest", ["#1E1B4B", "#FDE68A"], True, False),
    ("Race car driver", "a little race car driver in a go-kart", "golden", ["#991B1B", "#F8FAFC"], False, False),
    ("Firefighter", "a little firefighter in a helmet next to a red fire engine", "golden", ["#991B1B", "#FDE68A"], False, False),
    ("Little doctor", "a little doctor with a stethoscope in a bright clinic", "studio", ["#0369A1", "#F8FAFC"], False, False),
    ("Little chef", "a little chef in a tall hat baking cupcakes", "studio", ["#9D174D", "#FDE68A"], False, False),
    ("Rock star", "a little rock star with a toy guitar on a stage", "neon_city", ["#7F1D1D", "#F97316"], False, False),
    ("Storybook", "a storybook watercolour illustration", "watercolor", ["#0E7490", "#FDE68A"], False, False),
    ("3D cartoon", "a cute 3D animated movie character", "cartoon", ["#0369A1", "#FDE68A"], True, False),
    ("Clay figure", "a handmade clay stop-motion figure", "cartoon", ["#9A3412", "#FED7AA"], True, False),
    ("Comic hero", "a bold comic book illustration with ink lines and flat colours", "comic", ["#1D4ED8", "#FDE047"], False, False),
    ("Snow day", "playing in the snow with a snowman", "snow", ["#0F172A", "#E0F2FE"], False, False),
    ("Birthday party", "at a birthday party with balloons, confetti and a cake", "confetti", ["#7C3AED", "#F59E0B"], False, True),
    # seasonal
    ("Diwali lights", "dressed in festive clothes at a Diwali celebration surrounded by glowing diyas and string lights", "golden", ["#7C2D12", "#F4C95D"], False, True),
    ("Eid joy", "dressed in festive clothes at an Eid celebration with lanterns and sweets", "golden", ["#134E4A", "#F4C95D"], False, True),
    ("Christmas elf", "as a cheerful Christmas elf in a green and red outfit in Santa's snowy workshop", "snow", ["#14532D", "#DC2626"], False, True),
    ("Graduation", "a proud little graduate in a tiny cap and gown holding a rolled diploma", "golden", ["#1E3A8A", "#F4C95D"], False, True),
]


def _slug(group: str, name: str) -> str:
    return group + "-" + "".join(c if c.isalnum() else "-" for c in name.lower()).strip("-").replace("--", "-")


LOOKS: dict[str, Look] = {}
for group, rows in (("men", MEN), ("women", WOMEN), ("kids", KIDS)):
    for name, scene, effect, palette, pro, new in rows:
        who = {"men": "the man", "women": "the woman", "kids": "the child"}[group]
        safe = " Wholesome and age-appropriate." if group == "kids" else ""
        prompt = f"Transform this photo so that {who} appears as {scene}. {KEEP}{safe} High detail, beautiful lighting."
        lk = Look(_slug(group, name), name, group, scene, effect, palette, pro, new, prompt)
        LOOKS[lk.id] = lk

assert (len(MEN), len(WOMEN), len(KIDS)) == (44, 44, 24)
assert len(LOOKS) == 112, len(LOOKS)
