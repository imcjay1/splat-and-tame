"""Pass 4 pets (13 Dec 2026): unused pack animals recoloured for the sky islands, plus Shiny and Gold atlases,
evolution (fuse) tiers and FBX exports. Blender via MCP; every output is Mac-only and git-ignored.

exec order (one namespace g):
    for f in ("turntable.py", "addons.py", "creatures_meadow_candy.py", "creatures_extra.py",
              "creatures_new_species.py", "creatures_pass4.py"): exec(open(T + f).read(), g)
    g["build4"]("Clovertoe")            # recolour, add-ons, dab, atlas + Shiny + Gold, roblox.json, FBX
    g["render4"]("Clovertoe")           # hero + 8-frame sheet to art-direction/renders_local/pass4/<Id>/
    g["safe_cleanup"]()

Shared-session safety: no purge_all(), no .blend copies of the session, FBX exports only this creature's
armature, meshes and the NLA strips on its own armature (never bake_anim_use_all_actions).

Configs here hold no pack data: ids, colours, add-on recipes. The pack files stay in assets/creatures/<World>/.
"""
import os, math, json, colorsys
import numpy as np

P4_OUT = ROOT + "/creatures/pass4"
P4_RENDERS = ROOT + "/art-direction/renders_local/pass4"

# src -> (world, biome folder, height studs, game_scale)   (from _pack_docs/animals.csv)
PACK4 = {
    "Clownfish": ("Deep Blue", "Coral Reef", 11.81, 2.553), "SeaTurtle": ("Deep Blue", "Coral Reef", 20.34, 3.462),
    "WhaleShark": ("Deep Blue", "Coral Reef", 43, 10.0), "SeaOtter": ("Deep Blue", "Kelp Forest", 24.75, 3.96),
    "Lobster": ("Deep Blue", "Kelp Forest", 35.0, 4.912), "LeafySeaDragon": ("Deep Blue", "Kelp Forest", 49.5, 6.387),
    "HermitCrab": ("Deep Blue", "Sunken Ship", 21.0, 3.17), "Swordfish": ("Deep Blue", "Sunken Ship", 24.88, 6.548),
    "Hammerhead": ("Deep Blue", "Sunken Ship", 57.75, 9.957), "Kraken": ("Deep Blue", "Sunken Ship", 90.0, 11.613),
    "VampireSquid": ("Deep Blue", "Glowing Trench", 48.75, 6.393), "SeaPig": ("Deep Blue", "Lost Atlantis", 35.69, 5.492),
    "GhostShark": ("Deep Blue", "Lost Atlantis", 33.75, 9.375), "SeaSerpent": ("Deep Blue", "Lost Atlantis", 82.5, 10.82),
    "Megalodon": ("Deep Blue", "Lost Atlantis", 94.92, 21.094),
    "Compy": ("Dino Valley", "Fern Valley", 10.18, 2.121), "Protoceratops": ("Dino Valley", "Fern Valley", 10.87, 2.174),
    "Stegosaurus": ("Dino Valley", "Fern Valley", 16.45, 3.356), "Triceratops": ("Dino Valley", "Fern Valley", 20.57, 4.286),
    "Brachiosaurus": ("Dino Valley", "Fern Valley", 36.47, 5.286), "Glyptodon": ("Dino Valley", "Tar Pits", 11.15, 2.535),
    "DireWolf": ("Dino Valley", "Tar Pits", 17.91, 4.071), "TerrorBird": ("Dino Valley", "Tar Pits", 28.19, 4.621),
    "Sabertooth": ("Dino Valley", "Tar Pits", 28.43, 6.181), "Archaeopteryx": ("Dino Valley", "Amber Cliffs", 9.28, 1.894),
    "Microraptor": ("Dino Valley", "Amber Cliffs", 8.4, 2.708), "Pteranodon": ("Dino Valley", "Amber Cliffs", 16.51, 2.847),
    "Dilophosaurus": ("Dino Valley", "Amber Cliffs", 28.9, 5.07), "Quetzalcoatlus": ("Dino Valley", "Amber Cliffs", 38.5, 5.5),
    "Pachy": ("Dino Valley", "Volcano Basin", 11.58, 2.464), "Ankylosaurus": ("Dino Valley", "Volcano Basin", 12.95, 3.5),
    "Velociraptor": ("Dino Valley", "Volcano Basin", 21.28, 3.8), "Spinosaurus": ("Dino Valley", "Volcano Basin", 26.47, 5.633),
    "TRex": ("Dino Valley", "Volcano Basin", 37.52, 7.817), "Beelzebufo": ("Dino Valley", "Primal Swamp", 11.79, 2.456),
    "Diplocaulus": ("Dino Valley", "Primal Swamp", 11.45, 3.182), "Sarcosuchus": ("Dino Valley", "Primal Swamp", 18.25, 4.803),
    "Plesiosaurus": ("Dino Valley", "Primal Swamp", 30.34, 5.231), "Mosasaurus": ("Dino Valley", "Primal Swamp", 32.5, 8.333),
    "AbyssLeviathan": ("Deep Blue", "Glowing Trench", 108.0, 13.714),
    "LuckyCat": ("Special", "", 4.5, 0.882), "GuardDog_Scout": ("Helpers", "", 3.24, 1.4),
    "GuardDog_Ranger": ("Helpers", "", 3.24, 1.4), "GuardDog_Alpha": ("Helpers", "", 3.24, 1.4),
}
TARGET_H4 = {"Common": 3.4, "Uncommon": 3.8, "Rare": 4.0, "Epic": 5.0, "Legendary": 5.4, "Mythic": 5.8}
NAVY = "#2A2340"

def _pack_path(src):
    w, b, _, _ = PACK4[src]
    cands = ["%s/creatures/%s/%s/%s/%s.blend" % (ROOT, w, b, src, src), "%s/creatures/%s/%s/%s.blend" % (ROOT, w, src, src),
             "%s/creatures/%s/%s/%s/%s.blend" % (ROOT, w, w, src, src)]
    for c in cands:
        if os.path.exists(c):
            return c
    raise FileNotFoundError(src)

def R(base, shade, light):
    return [base, shade, light]

def _lerp(h1, h2, k):
    a, b = hex_to_rgb(h1), hex_to_rgb(h2)
    c = a + (b - a) * k
    return "#%02X%02X%02X" % tuple(int(round(x * 255)) for x in np.clip(c, 0, 1))

def ramp_of(h):
    """base, shade (darker, slightly cooler), light (towards cream) from one hex."""
    return R(h, _lerp(h, "#2A2340", 0.28), _lerp(h, "#FFF8EC", 0.55))

# Pass 4 override (this exec namespace only): the dino and deep-sea packs paint dark TEAL stripes and spots, which the
# shared recolour kept as navy eye pixels. Navy now also needs blue clearly above green.
def recolour_pixels(rgb, ramp_hex, accent_hex=None, protect_lo=0.14, protect_hi=0.985, contrast=0.9, keep=None, dark_fur=False):
    """Recolour a region of atlas pixels to a target ramp, keeping the pack's baked shading and per-voxel jitter.

    ramp_hex = [base, shade, light]: each pixel lands on the base->shade or base->light axis by its own brightness
    relative to the region's median, so darker voxels become the shade colour and lighter ones the light colour.
    accent_hex (same shape) recolours pixels clearly more saturated than the region (inner ears, nose, mouth).
    Eyes (near black) and highlights (near white) are untouched.
    """
    flat = rgb.reshape(-1, 3).astype(np.float32)
    l = lum(flat)
    neutral = keep if keep is not None else np.zeros(len(flat), dtype=bool)   # the pack's white eye glints stay white
    move = (l > protect_lo) & (l < protect_hi) & (flat.max(1) > 0.35) & ~neutral   # navy eyes and outlines stay
    if dark_fur:   # dark brown fur is recoloured; only navy (blue-dominant) eye pixels and the very darkest outlines stay
        navy = (flat[:, 2] > flat[:, 0] * 1.8 + 0.04) & (flat[:, 2] > flat[:, 1] * 1.3 + 0.02) & (flat.max(1) < 0.45) & (dark_fur != 2)
        move = (l > 0.003) & (l < protect_hi) & ~neutral & ~navy
    if not move.any():
        return rgb
    res = flat.copy()
    acc = np.zeros(len(flat), dtype=bool)
    if accent_hex:
        sat = rgb_to_hsv(flat)[:, 1]
        acc = move & (sat > np.median(sat[move]) + 0.15)
        if acc.any():
            res[acc] = _ramp_apply(flat, l, acc, [hex_to_rgb(h) for h in accent_hex], contrast)
    main = move & ~acc
    if main.any():
        res[main] = _ramp_apply(flat, l, main, [hex_to_rgb(h) for h in ramp_hex], contrast)
    return res.reshape(rgb.shape)


# ---------------------------------------------------------------------------------- the species table
# Each entry: name, src, rarity, island, body hex, extra part colours, accent hex, dab hex, add-on recipe, brief.
# Add-on recipe keys (by rarity, style sheet): pattern (Uncommon), trim (Rare), shards (Epic), wings/halo/crown (Legendary).
S4 = {}

def sp(cid, name, src, rarity, island, body, parts=None, accent="#E8A0B0", dab="#FFD166", recipe=None, brief="",
       movement="Walk", trait="Coins", eyes=True, contrast=0.8, flat=None, white_ok=False, remove=None, soften=False):
    S4[cid] = dict(id=cid, name=name, src=src, rarity=rarity, island=island, body=body, parts=parts or {}, accent=accent,
                   dab=dab, recipe=recipe or {}, brief=brief, movement=movement, trait=trait, eyes=eyes,
                   contrast=contrast, flat=flat or {}, white_ok=white_ok, remove=remove or [], soften=soften)

# ---- Puffmeadow (pastoral: leaf greens, cream, butter, clover, blossom). Commons to Epic, one Legendary.
sp("Clovertoe", "Clovertoe", "Compy", "Common", "Meadow", "#BFE67A",
   parts={"Crest": "#FF9DB8", "Jaw": "#D6F09A"}, dab="#FF9DB8",
   soften=True, brief="Tiny spring-green dino with a pink blossom crest; scampers in the grass.", trait="Speed")
sp("Dandywing", "Dandywing", "Archaeopteryx", "Common", "Meadow", "#FFE08A",
   parts={"WingL": "#FFF3C8", "WingR": "#FFF3C8", "Tail1": "#FFF3C8", "Tail2": "#FFF3C8", "GlowL": "#FFFFFF", "GlowR": "#FFFFFF", "Glow": "#FFFFFF"},
   dab="#7BC96F", brief="Butter-yellow dino bird with dandelion-fluff wings.", movement="Hover", trait="Luck")
sp("Mushbelly", "Mushbelly", "Beelzebufo", "Common", "Meadow", "#A8D88A",
   parts={"Throat": "#FFF2D0", "Shrooms": "#FF8F8F", "Tongue": "#FF9DB8"}, dab="#FFD166",
   brief="Round meadow frog with a cap of spotted toadstools on its back.", trait="Coins")
sp("Bonkle", "Bonkle", "Pachy", "Uncommon", "Meadow", "#F6E2B8",
   parts={"Head": "#FFC8A0"}, dab="#7BC96F", recipe={"spots": ("#E8A070", ["Body", "Tail1"])},
   brief="Oat-cream dome-head with peach freckles (Uncommon pattern); headbutts dandelions.", trait="Paint")
sp("Frillbud", "Frillbud", "Protoceratops", "Uncommon", "Meadow", "#C8E89A",
   parts={"Frill": "#FFB0C8"}, dab="#FFD166", recipe={"stripes": ("#9CCB6A", ["Body"])},
   brief="Leafy-green baby horned dino whose frill is a ring of pink petals; striped back (Uncommon pattern).", trait="Luck")
sp("Thistledome", "Thistledome", "Glyptodon", "Uncommon", "Meadow", "#E8C890",
   parts={"Head": "#F6E2C0", "Tail2": "#B890E0"}, dab="#B890E0", recipe={"spots": ("#B890E0", ["Body"])},
   brief="Honey-shelled armadillo dome dotted with thistle-purple tufts (Uncommon pattern).", trait="Coins")
sp("Puddlepaw", "Puddlepaw", "SeaOtter", "Rare", "Meadow", "#A8703F",
   parts={"Head": "#D2A070", "Urchin": "#FFF3A0", "Bubble": "#CFE8FF"}, dab="#7BC96F",
   recipe={"trim": [("Tail2", 1, -1, "#FFE06A")], "flowercrown": "Head"},
   brief="Hazel otter floating on its back hugging a dandelion; daisy crown and glowing tail tip (Rare trim).",
   movement="Hover", trait="Coins", remove=["Bubble"])
sp("Bloomnewt", "Bloomnewt", "Diplocaulus", "Rare", "Meadow", "#FFC8D8",
   parts={"Blades": "#FFF0A0", "Spots": "#9CCB6A"}, dab="#7BC96F", recipe={"trim": [("Blades", 0, 1, "#FFF06A"), ("Blades", 0, -1, "#FFF06A")]}, flat={"Spots": "#B8E08A"},
   brief="Blossom-pink boomerang-head newt with buttercup head-blades that glow at the tips (Rare trim).", trait="Reach")
sp("Hedgeback", "Hedgeback", "Stegosaurus", "Epic", "Meadow", "#9CCB6A",
   parts={"Plates": "#FF9DB8", "PlateGlow": "#FFF1A0", "Head": "#B8DC86"}, dab="#FFD166",
   recipe={"shards": ("Body", "#FFE06A"), "trim": [("Plates", 2, 1, "#FFB0D0")]},
   brief="Hedge-green stegosaur whose back plates are blooming petals with glowing pollen (Epic animated part).", trait="Paint")
sp("Islandback", "Islandback", "WhaleShark", "Legendary", "Meadow", "#9CC8F0",
   parts={"Island": "#9CD47A", "Palm": "#6FB85A", "Lighthouse": "#FFF3E0", "FinL": "#B8DAF8", "FinR": "#B8DAF8"}, dab="#FF9DB8",
   recipe={"spots": ("#FFFFFF", ["Body", "Head"]), "halo": "Body", "aura": "meadow"},
   brief="Sky whale-shark carrying a tiny meadow island with a lighthouse; cloud spots, halo and petal aura (Legendary).",
   movement="Fly", trait="Coins")

# ---- Sugar Shelf (sweets: bubblegum, mint, caramel, lemon, icing). Common to Legendary.
sp("Gumguppy", "Gumguppy", "Clownfish", "Common", "Candy", "#FF9CCB",
   parts={"Crown": "#FFF3A0", "Dorsal": "#9FF2D8", "FinL": "#9FF2D8", "FinR": "#9FF2D8"}, dab="#9FF2D8",
   brief="Bubblegum-pink sky guppy with mint fins and a lemon-drop crown; bobs through the air.", movement="Hover", trait="Speed")
sp("Mochipig", "Mochipig", "SeaPig", "Common", "Candy", "#FFE0EC",
   parts={"Crown": "#9FF2D8", "Sash": "#FF9CCB", "Feelers": "#FFC8E0"}, dab="#9FF2D8",
   brief="Squishy strawberry-mochi pig with a mint ribbon sash.", trait="Coins")
sp("Cupcrab", "Cupcrab", "HermitCrab", "Uncommon", "Candy", "#FF9F8A",
   parts={"Chest": "#F2C98A", "Lid": "#FFF2E4", "ClawL": "#FF8F8F", "ClawR": "#FF8F8F"}, dab="#FF9CCB",
   recipe={"stripes": ("#FF9CCB", ["Chest"])},
   brief="Peach hermit crab living in a cupcake: caramel case with pink stripes (Uncommon pattern) and an icing lid.", trait="Luck")
sp("Taffyhorse", "Taffyhorse", "LeafySeaDragon", "Rare", "Candy", "#B8F0D8",
   parts={"FinL": "#FFB8D8", "FinR": "#FFB8D8", "Tail3": "#FFB8D8"}, dab="#FF9CCB",
   recipe={"stripes": ("#FFF0BE", ["Body", "Neck", "Tail1", "Tail2"]), "trim": [("Tail3", 2, -1, "#FF4FA8")]},
   brief="Mint sea-horse dragon twisted with lemon taffy stripes; ribbon fins and a glowing curl tip (Rare trim).",
   movement="Hover", trait="Reach")
sp("Jamclaw", "Jamclaw", "Lobster", "Rare", "Candy", "#FF7FA0",
   parts={"ClawL": "#FF4F7A", "ClawR": "#FF4F7A", "Tail2": "#FFE0EC"}, dab="#9FF2D8",
   recipe={"trim": [("ClawL", 1, -1, "#FFE6F2"), ("ClawR", 1, -1, "#FFE6F2")], "crown": ("Head", "#FFF3A0")},
   brief="Raspberry-jam lobster with icing-tipped claws and a lemon-drop crown (Rare).", trait="Paint")
sp("Shellcake", "Shellcake", "SeaTurtle", "Epic", "Candy", "#B8F0D8",
   parts={"Lid": "#F2C98A", "Chest": "#FFE6BE", "Anemone": "#FF9CCB", "CoralPink": "#FF9CCB", "CoralPurple": "#C9A6FF"}, dab="#FF9CCB",
   recipe={"shards": ("Lid", "#FF8FC7")},
   brief="Mint sky turtle with a layer-cake shell topped with frosting and glowing sugar crystals (Epic animated part).",
   movement="Hover", trait="Coins")
sp("Sprinkletops", "Sprinkletops", "Triceratops", "Epic", "Candy", "#FFC2DD",
   parts={"Runes": "#9FF2D8", "Head": "#FFD8E8"}, dab="#FFF3A0",
   recipe={"spots": ("#9FF2D8", ["Body"]), "shards": ("Body", "#FFF3A0")},
   brief="Strawberry-ice triceratops covered in sprinkles; its frill runes glow mint and pulse (Epic).", trait="Paint")
sp("Sugarneck", "Sugarneck", "Brachiosaurus", "Legendary", "Candy", "#F2C98A",
   parts={"Canopy": "#FFB8D8", "Eggs": "#FFF3A0", "Neck1": "#F8D8A0", "Neck2": "#F8D8A0"}, dab="#FF9CCB",
   recipe={"spots": ("#FF9CCB", ["Body"]), "wings": ("Body", "#FFC6D9"), "crown": ("Head", "#FFF3A0"), "aura": "candy"},
   brief="Caramel long-neck carrying a candyfloss canopy; candy wings and crown, sugar-sparkle aura (Legendary).", trait="Luck")
sp("Gumdragon", "Gumdragon", "Kraken", "Legendary", "Candy", "#C9A6FF",
   parts={"Wheel": "#FFF2E4", **{"Tent%d" % i: "#FF9CCB" for i in range(1, 9)}}, dab="#9FF2D8",
   recipe={"halo": "Body", "trim": [("Tent%d" % i, 2, -1, "#FFF3A0") for i in (3, 4, 5, 6)], "aura": "candy"},
   brief="Grape-gummy sky kraken with bubblegum arms tipped in glowing lemon, a sugar halo (Legendary).",
   movement="Hover", trait="Paint")

# ---- Glassreach (ice and gem: ice blue, lilac, aqua, frost white). Uncommon to Legendary.
sp("Frostflit", "Frostflit", "Microraptor", "Uncommon", "Crystal", "#7FB8F0",
   parts={"WingL": "#C9B6FF", "WingR": "#C9B6FF", "Wing2L": "#C9B6FF", "Wing2R": "#C9B6FF", "Gem": "#BFF6FF"}, dab="#7FE6FF",
   recipe={"stripes": ("#E6F4FF", ["Tail1", "Tail2"])},
   brief="Ice-blue four-winged glider with lilac frost feathers and a frost-striped tail (Uncommon).", movement="Fly", trait="Speed")
sp("Floeneck", "Floeneck", "Plesiosaurus", "Uncommon", "Crystal", "#8FC8F0",
   parts={"Shell": "#E6F4FF", "Neck1": "#A8D8F8", "Neck2": "#A8D8F8"}, dab="#C9B6FF",
   recipe={"spots": ("#E6F4FF", ["Body"])},
   brief="Pale-aqua long-neck floater with an ice-floe saddle and frost freckles (Uncommon).", movement="Hover", trait="Luck")
sp("Glintclaw", "Glintclaw", "Velociraptor", "Rare", "Crystal", "#9C90D8",
   parts={"Crest": "#7FE6FF", "Fan": "#7FE6FF", "SickleL": "#E6F4FF", "SickleR": "#E6F4FF"}, dab="#7FE6FF",
   recipe={"trim": [("Crest", 2, 1, "#BFF6FF"), ("Fan", 2, 1, "#BFF6FF")]},
   brief="Lilac raptor with an aqua crystal crest and tail fan that glow at the tips (Rare trim).", trait="Speed")
sp("Rimewolf", "Rimewolf", "DireWolf", "Rare", "Crystal", "#D8E8F8",
   parts={"Mane": "#A8C8F0", "EarL": "#9CB8E8", "EarR": "#9CB8E8"}, dab="#C9B6FF",
   recipe={"trim": [("Tail1", 2, 1, "#BFF6FF")], "crown": ("Head", "#BFF6FF")},
   brief="Frost-white wolf with an icicle mane, ice crown and glowing tail tip (Rare).", trait="Paint")
sp("Glaciblade", "Glaciblade", "Swordfish", "Rare", "Crystal", "#6F9FE8",
   parts={"Cutlass": "#D8FAFF", "Hat": "#C9B6FF", "Dorsal": "#C9B6FF", "FinL": "#C9B6FF", "FinR": "#C9B6FF"}, dab="#7FE6FF",
   recipe={"trim": [("Dorsal", 2, 1, "#BFF6FF")]}, flat={"Hat": "#C9B6FF", "Cutlass": "#D8FAFF"},
   brief="Periwinkle sky swordfish with an icicle bill and frosted lilac fins that glow (Rare).", movement="Fly", trait="Reach")
sp("Gemcloak", "Gemcloak", "VampireSquid", "Epic", "Crystal", "#8C80D8",
   parts={"WingL": "#C9B6FF", "WingR": "#C9B6FF", **{"Tent%d" % i: "#B8A8F0" for i in range(1, 9)}}, dab="#7FE6FF",
   recipe={"shards": ("Body", "#E98AE0")},
   brief="Amethyst cloak-squid whose mantle sprouts pulsing pink geodes (Epic animated part).", movement="Hover", trait="Luck")
sp("Frostfang", "Frostfang", "Sabertooth", "Epic", "Crystal", "#E6F0FA",
   parts={"Armor": "#9AD8FF", "Mane": "#C9B6FF", "Glow": "#7FE6FF"}, dab="#C9B6FF",
   recipe={"shards": ("Body", "#7FE6FF"), "stripes": ("#B8C8E8", ["Tail1", "Tail2"])},
   brief="Snow sabre-cat in ice-crystal armour; shards along its spine pulse aqua (Epic).", trait="Paint")
sp("Lumicoil", "Lumicoil", "SeaSerpent", "Epic", "Crystal", "#7FD8E8",
   parts={"Gem": "#E98AE0", "FinL": "#C9B6FF", "FinR": "#C9B6FF"}, dab="#C9B6FF",
   recipe={"shards": ("Seg2", "#BFF6FF")},
   soften=True, brief="Aqua sky serpent with a pink gem brow and glowing ice spines along its coils (Epic).", movement="Fly", trait="Reach")
sp("Gemwing", "Gemwing", "Quetzalcoatlus", "Legendary", "Crystal", "#B8C8F8",
   parts={"CrystalsL": "#E98AE0", "CrystalsR": "#E98AE0", "WingTipL": "#7FE6FF", "WingTipR": "#7FE6FF"}, dab="#7FE6FF",
   recipe={"halo": "Head", "crown": ("Head", "#BFF6FF"), "aura": "crystal"},
   brief="Giant frost-lilac sky pterosaur with gem-crusted wings, an ice crown and halo, crystal aura (Legendary).",
   movement="Fly", trait="Luck")
sp("Lanterngator", "Lanterngator", "Sarcosuchus", "Legendary", "Crystal", "#8FA8E0",
   parts={"Lantern": "#BFF6FF", "Swamp": "#C9B6FF"}, dab="#7FE6FF",
   recipe={"shards": ("Body", "#BFF6FF"), "wings": ("Body", "#D8E8FF"), "aura": "crystal"},
   brief="Glacier-blue sky gator with a glowing ice lantern, crystal spine and frost wings (Legendary).", trait="Coins")

# ---- Thunderhead (storm: light storm-silver bodies, teal, electric yellow, dusk violet). Rare to Legendary.
sp("Duskfin", "Duskfin", "GhostShark", "Rare", "Storm", "#B4C5DA",
   parts={"Skull": "#B4C5DA", "Skeleton": "#FFE14D", "Skeleton2": "#FFE14D", "Skeleton3": "#FFE14D"}, dab="#3FE0D0",
   recipe={"trim": [("Dorsal", 2, 1, "#FFE14D")]},
   brief="Pale storm shark with lightning seams down its sides and a sparking fin tip (Rare).", movement="Fly", trait="Speed")
sp("Squallwing", "Squallwing", "Pteranodon", "Rare", "Storm", "#C0CDE0",
   parts={"Crest": "#3FE0D0", "CrestGlow": "#FFE14D", "WingTipL": "#3FE0D0", "WingTipR": "#3FE0D0"}, dab="#FFE14D",
   recipe={"trim": [("Crest", 2, -1, "#FFE14D")]},
   brief="Silver sky pterosaur with teal wing tips and a crest that crackles yellow (Rare).", movement="Fly", trait="Reach")
sp("Thunderbeak", "Thunderbeak", "TerrorBird", "Epic", "Storm", "#AFC0D8",
   parts={"Crest": "#FFE14D", "WingL": "#7A8EAE", "WingR": "#7A8EAE"}, dab="#3FE0D0",
   recipe={"shards": ("Body", "#FFE14D")},
   soften=True, brief="Storm-silver runner bird with a bolt crest; lightning flickers along its back (Epic).", trait="Speed")
sp("Sparkfrill", "Sparkfrill", "Dilophosaurus", "Epic", "Storm", "#B8D0E0",
   parts={"Crests": "#3FE0D0", "Insects": "#FFE14D", "Spikes": "#7A8EAE"}, dab="#FFE14D",
   recipe={"shards": ("Body", "#3FE0D0"), "trim": [("Crests", 2, 1, "#FFE14D")]},
   soften=True, brief="Pale teal crested dino ringed by spark fireflies; its crests glow and the spine pulses (Epic).", trait="Paint")
sp("Boltclub", "Boltclub", "Ankylosaurus", "Epic", "Storm", "#A8B8D0",
   parts={"Lava": "#FFE14D", "ClubLava": "#FFE14D", "Head": "#C0CDE0"}, dab="#3FE0D0",
   recipe={"shards": ("Body", "#FFE14D")},
   brief="Armoured storm ankylosaur whose plates and tail club crackle with yellow lightning (Epic).", trait="Coins")
sp("Thunderhammer", "Thunderhammer", "Hammerhead", "Epic", "Storm", "#9FB4D0",
   parts={"Chain": "#FFE14D", "Dorsal": "#3FE0D0"}, dab="#FFE14D",
   recipe={"stripes": ("#DCE6F2", ["Body"]), "shards": ("Body", "#3FE0D0")},
   brief="Storm-blue sky hammerhead with cloud stripes and a storm chain that glows (Epic).", movement="Fly", trait="Reach")
sp("Stormsail", "Stormsail", "Spinosaurus", "Legendary", "Storm", "#B4C5DA",
   parts={"Sail": "#3FE0D0", "TailLava": "#FFE14D"}, dab="#FFE14D",
   recipe={"trim": [("Sail", 2, 1, "#FFE14D")], "halo": "Head", "aura": "storm"},
   soften=True, brief="Silver spinosaur with a teal storm sail edged in lightning, a thunder halo and storm aura (Legendary).", trait="Paint")
sp("Thunderjaw", "Thunderjaw", "TRex", "Legendary", "Storm", "#C0CDE0",
   parts={"Lava": "#FFE14D", "Magma": "#3FE0D0"}, dab="#3FE0D0",
   recipe={"crown": ("Head", "#FFE14D"), "wings": ("Body", "#E6ECF5"), "aura": "storm"},
   soften=True, brief="Chunky storm-silver T-rex with cloud wings and a lightning crown; storm aura (Legendary).", trait="Coins")
sp("Tempestacle", "Tempestacle", "Mosasaurus", "Legendary", "Storm", "#9FB4D0",
   parts={"Throat": "#E6ECF5"}, dab="#FFE14D",
   recipe={"stripes": ("#FFE14D", ["Body", "Tail1"]), "halo": "Head", "aura": "storm"},
   brief="Sky mosasaur striped with lightning, wearing a thunder halo; storm aura (Legendary).", movement="Fly", trait="Luck")
sp("Voltjaw", "Voltjaw", "Megalodon", "Legendary", "Storm", "#A8B8D0",
   parts={"Crown": "#FFE14D", "Glow": "#3FE0D0"}, dab="#FFE14D",
   recipe={"wings": ("Body", "#E6ECF5"), "aura": "storm"},
   soften=True, brief="Storm-cloud megalodon with a lightning crown and cloud wings, flies in a storm aura (Legendary).", movement="Fly", trait="Paint")

# ---- Hub / event special (coin pet; showcases the Gold finish)
sp("Fortunepaw", "Fortune Paw", "LuckyCat", "Epic", "Hub", "#FFF2E4",
   parts={"Cushion": "#FF9CCB", "Coin": "#FFD166", "Collar": "#7FE6FF"}, dab="#7BC96F",
   recipe={"shards": ("Body", "#FFD166")},
   brief="Cream beckoning cat on a pink cushion holding a paint coin; suggested daily-reward or event pet (Epic).", trait="Coins")

# ---- Burrowpup evolution line (the pack's own helper forms, recoloured as Burrowpup tiers)
for _cid, _src, _tier in (("BurrowpupT2", "GuardDog_Scout", 2), ("BurrowpupT3", "GuardDog_Alpha", 3)):
    sp(_cid, "Burrowpup" + (" Scout" if _tier == 2 else " Chief"), _src, "Uncommon", "Meadow", "#F6E7C8",
       parts={"EarL": "#9A6644", "EarR": "#9A6644", "Scarf": "#9AD8FF", "Goggles": "#C9B6FF", "Backpack": "#9A6644", "Antenna": "#FFD166",
              "Crown": "#FFD166", "Cape": "#9AD8FF", "Pendant": "#7FE6FF", "Spinner": "#FFD166", "GlowEyes": "#2A2340"},
       dab="#7BC96F", recipe={"spots": ("#9A6644", ["Body"])}, white_ok=True,
       brief="Burrowpup fuse tier %d: the same pup %s." % (_tier, "with goggles, scarf and backpack" if _tier == 2 else "with a crown, cape and pendant"))
    S4[_cid]["evolves"] = ("Burrowpup", _tier)

P4_IDS = [k for k in S4 if not k.startswith("Burrowpup")]

# ---------------------------------------------------------------------------------- add-on recipes (voxel units)

def _vox_bounds(info, g, v, o):
    lo, hi, _ = info[g]
    return (lo - o) / v, (hi - o) / v

def _recipe_addons(c, info, v, o):
    out = []; r = c["recipe"]
    if "trim" in r:
        for i, (g, ax, sg, col) in enumerate(r["trim"]):
            if g in info:
                out.append(dict(name="Trim%d" % (i + 1), kind="tip", parent=g, axis=ax, depth=1, sign=sg, shell=False, colour=col, material="Neon",
                                note="Rare trim: glowing tip"))
    if "shards" in r:
        g, col = r["shards"]
        if g in info:
            lo, hi = _vox_bounds(info, g, v, o); cx = (lo[0] + hi[0]) / 2
            n = 4; cs = []
            for k in range(n):
                y = lo[1] + (hi[1] - lo[1]) * (0.2 + 0.6 * k / (n - 1))
                cs.append((cx + (0.8 if k % 2 else -0.8), y, hi[2] + 0.9 + (k % 2) * 0.6))
            out.append(dict(name="Shard", kind="free", parent=g, centres=cs, size=[(1.6, 1.6, 2.6 + (k % 2)) for k in range(n)], colour=col, material="Neon",
                            motion="Epic animated part: each shard pulses Neon brightness 1 to 1.7 and scale 1 to 1.15 over 1.8 s, staggered 0.25 s front to back, loop."))
    if "crown" in r:
        g, col = r["crown"][:2]
        k = r["crown"][2] if len(r["crown"]) > 2 else 1.0     # fuse tiers pass 2.2 (14 Dec: tier crowns were too small)
        if g in info:
            lo, hi = _vox_bounds(info, g, v, o); cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
            if k == 1.0:
                z = hi[2] + 0.6
                cs = [(cx - 2, cy, z), (cx, cy - 1.2, z + 0.5), (cx + 2, cy, z), (cx, cy + 1.2, z)]
                sz = [(1.2, 1.2, 1.6), (1.2, 1.2, 2.6), (1.2, 1.2, 1.6), (1.2, 1.2, 1.6)]
            else:
                # a band of 5 points around the crown of the head, the front one tallest, sitting on the head top
                rad = float(np.clip(min(hi[0] - lo[0], hi[1] - lo[1]) * 0.28, 2.0, 5.0)) * (k / 2.2) ** 0.5
                z = hi[2] + 0.4 * k
                angs = [-90, -18, 54, 126, 198]
                cs = [(cx + rad * math.cos(math.radians(a)), cy + rad * math.sin(math.radians(a)), z + (0.5 * k if a == -90 else 0)) for a in angs]
                sz = [(1.2 * k, 1.2 * k, (2.6 if a == -90 else 1.8) * k) for a in angs]
            out.append(dict(name="Crown", kind="free", parent=g, centres=cs, size=sz, colour=col, material="Neon", note="crown points"))
    if "flowercrown" in r:
        g = r["flowercrown"]
        if g in info:
            lo, hi = _vox_bounds(info, g, v, o); cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2; z = hi[2] + 0.3
            cs = [(cx + 2.2 * math.cos(a), cy + 2.2 * math.sin(a), z) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)]
            out.append(dict(name="Daisy", kind="free", parent=g, centres=cs, size=(1.3, 1.3, 1.0), colour="#FFFFFF", material="SmoothPlastic",
                            colours=["#FFFFFF", "#FFF06A"] * 3, note="Rare themed feature: daisy crown"))
    if "halo" in r:
        # 14 Dec: the ring sits 3 voxels above the creature's highest voxel (islands, crowns and spines included),
        # centred over the head, with chunkier saturated-gold cubes so it reads against pale skies and pale bodies
        g = r["halo"]
        hg = "Head" if "Head" in info else g
        if hg in info:
            lo, hi = _vox_bounds(info, hg, v, o); cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
            top = max(float((info[k][1][2] - o[2]) / v) for k in info)
            bot = min(float((info[k][0][2] - o[2]) / v) for k in info)
            cs_ = float(np.clip((top - bot) * 0.05, 2.0, 4.0))          # cube size follows the creature's voxel height
            rad = float(np.clip(min(hi[0] - lo[0], hi[1] - lo[1]) * 0.45, 4.0, 10.0)) + cs_; z = top + 1.0 + cs_
            # tipped 15 degrees towards the front so it reads as a ring, not a line, from the low pen camera
            cs = [(cx + rad * math.cos(a), cy + rad * math.sin(a), z + rad * math.sin(a) * 0.27) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)]
            out.append(dict(name="Halo", kind="free", parent=hg, centres=cs, size=(cs_, cs_, cs_ * 0.75), colour="#FFD84D", material="Neon",
                            motion="Legendary halo: rotates once per 6 s about the vertical axis, bobs 0.3 studs over 3 s."))
    if "wings" in r:
        g, col = r["wings"]
        if g in info:
            lo, hi = _vox_bounds(info, g, v, o); cy = lo[1] + (hi[1] - lo[1]) * 0.35; z = hi[2] - 1
            for side, nm in ((1, "WingL"), (-1, "WingR")):
                x0 = hi[0] if side > 0 else lo[0]
                cs = [(x0 + side * (1.5 + 2.8 * k), cy + 1.2 * k, z + 2.0 * k) for k in range(4)]
                out.append(dict(name=nm, kind="free", parent=g, centres=cs, size=[(3.0, 8.0 - 1.4 * k, 4.4 - 0.6 * k) for k in range(4)], colour=col,
                                material="SmoothPlastic", motion="Legendary wings: flap 0 to 25 degrees about the body's long axis over 0.9 s, mirrored."))
    return out

def _pattern_list(c):
    pats = []; r = c["recipe"]
    if "spots" in r:
        col, groups = r["spots"]
        pats.append(dict(groups=groups, fn=None, _spots=True, ramp=ramp_of(col), contrast=0.9, dark=True))
    if "stripes" in r:
        col, groups = r["stripes"]
        pats.append(dict(groups=groups, fn=stripes(1, 4, 2), ramp=ramp_of(col), contrast=0.9, dark=True))
    for g, col in c["flat"].items():
        pats.append(flatten([g], ramp_of(col), contrast=1.2))
    return pats

AURA = {
    "meadow": "Legendary aura: PointLight FF9DB8 brightness 1.3 range 14 pulsing 1.0-1.5 over 3 s; 10 Neon petal motes (0.3 studs, FF9DB8/FFF1A0) orbit at 4 studs, one turn per 7 s. Trail: 3 petal cubes per footfall, fade 1.5 s.",
    "candy": "Legendary aura: PointLight FF8FC7 brightness 1.4 range 16; 12 Neon sugar crystals (FFF1A8/8FF0D0/FF8FC7) orbit at 4.5 studs, one turn per 6 s, twinkling. Trail: flat Neon sprinkle ring per footfall, fade 1.5 s.",
    "crystal": "Legendary aura: PointLight 9AD8FF brightness 1.5 range 16; 10 Neon ice shards (0.35 studs, BFF6FF/C9B6FF) orbit at 4.5 studs, one turn per 6 s, slow spin. Trail: frost-ring decal per footfall, fade 1.6 s.",
    "storm": "Legendary aura: PointLight FFE14D flicker 0.8-2.0 at random intervals, range 16; 8 cloud puffs (0.6 studs, E6ECF5) orbit at 5 studs, one Neon bolt (FFE14D) jumps between two puffs every 1.5-3 s. Trail: spark burst per footfall, fade 0.6 s.",
}

# ---------------------------------------------------------------------------------- face fixes
def _eye_fix(mesh, img):
    """Pack 'Eyes' parts (dino and deep-sea packs often have yellow, red or slit eyes): dark texels -> navy,
    the brightest texels -> white glint, so every pet reads friendly (style sheet: navy eyes, white glint)."""
    rects = part_pixel_rects(mesh)
    if "Eyes" not in rects:
        return
    px = read_px(img)
    for x0, y0, x1, y1 in rects["Eyes"]:
        sub = px[y0:y1, x0:x1]
        if not sub.size:
            continue
        l = lum(sub[..., :3]); hi = l >= np.percentile(l, 95)
        navy = hex_to_rgb(NAVY)
        sub[..., :3] = np.where(hi[..., None], np.array([1.0, 1.0, 1.0], dtype=np.float32), navy * (0.92 + 0.16 * (l[..., None] / max(l.max(), 1e-3))))
        px[y0:y1, x0:x1] = sub
    write_px(img, px)

def _soften_grin(mesh, img, cfg):
    """14 Dec: friendly faces on the toothy dino and shark templates. Tooth texels (near-white, unsaturated) on the
    head, jaw, neck and fangs parts take that part's own colour (light end), so the mouth reads as a closed smile;
    the darkest mouth-interior texels lift to the part's shade so no gaping black maw is left."""
    rects = part_pixel_rects(mesh); px = read_px(img)
    for g in ("Head", "Jaw", "Neck", "Fangs", "FangsJaw", "Throat"):
        if g not in rects:
            continue
        ramp = cfg["parts"].get(g, cfg["default"]); light = hex_to_rgb(ramp[2]); base = hex_to_rgb(ramp[0]); shade = hex_to_rgb(ramp[1])
        for x0, y0, x1, y1 in rects[g]:
            sub = px[y0:y1, x0:x1]
            if not sub.size:
                continue
            rgb = sub[..., :3]; hsv = rgb_to_hsv(rgb); l = lum(rgb)
            # tooth faces are whole white rectangles, so no "mostly white = body" guard here (only listed species run this)
            tooth = (hsv[..., 1] < 0.12) & (l > 0.84) & (sub[..., 3] > 0.5)
            j = 0.97 + 0.06 * ((np.arange(tooth.size).reshape(tooth.shape) * 7919) % 13) / 13.0
            sub[..., :3] = np.where(tooth[..., None], np.clip((base * 0.5 + light * 0.5)[None, None, :] * j[..., None], 0, 1), rgb)
            maw = (l < 0.10) & (sub[..., 3] > 0.5) & ~((rgb[..., 2] > rgb[..., 0] * 1.4) & (rgb[..., 2] > rgb[..., 1] * 1.3))
            sub[..., :3] = np.where(maw[..., None], shade[None, None, :] * 0.8, sub[..., :3])
            px[y0:y1, x0:x1] = sub
    write_px(img, px)

# ---------------------------------------------------------------------------------- Shiny and Gold atlases
STORM_IDS = set()   # filled below; Storm Shiny goes electric cyan and violet instead of a hue rotation

def shiny_storm_px(px):
    """Thunderhead Shiny (14 Dec): silver bodies have almost no hue, so a rotation turned them all pink. Low-saturation
    texels become electric cyan, saturated accents (yellow bolts, teal) become violet; values lift a little."""
    rgb = px[..., :3]; hsv = rgb_to_hsv(rgb); l = lum(rgb)
    keep = (px[..., 3] < 0.5) | (l < 0.12) | ((hsv[..., 1] < 0.04) & (l > 0.93))
    keep |= (rgb[..., 2] > rgb[..., 0] * 1.4) & (hsv[..., 2] < 0.32)
    h2 = hsv.copy()
    lowsat = hsv[..., 1] < 0.28
    h2[..., 0] = np.where(lowsat, 0.515, 0.765)
    h2[..., 1] = np.where(lowsat, np.clip(0.42 + hsv[..., 1], 0, 0.75), np.clip(hsv[..., 1] * 1.1 + 0.15, 0, 0.9))
    h2[..., 2] = np.clip(hsv[..., 2] * 1.05, 0, 1)
    out = px.copy(); out[..., :3] = np.where(keep[..., None], rgb, hsv_to_rgb(h2))
    return out

def shiny_px(px, hue_shift=0.42, sat_mul=1.15, val_mul=1.06):
    """Hue-rotated palette: navy eyes and white glints stay, everything else rotates hue and lifts a little."""
    rgb = px[..., :3]; hsv = rgb_to_hsv(rgb)
    l = lum(rgb)
    keep = (px[..., 3] < 0.5) | (l < 0.12) | ((hsv[..., 1] < 0.04) & (l > 0.9))
    navy = (rgb[..., 2] > rgb[..., 0] * 1.4) & (hsv[..., 2] < 0.32)
    keep |= navy
    h2 = hsv.copy(); h2[..., 0] = (hsv[..., 0] + hue_shift) % 1.0
    h2[..., 1] = np.clip(np.maximum(hsv[..., 1], 0.18) * sat_mul, 0, 1); h2[..., 2] = np.clip(hsv[..., 2] * val_mul, 0, 1)
    out = px.copy(); out[..., :3] = np.where(keep[..., None], rgb, hsv_to_rgb(h2))
    return out

GOLD_RAMP = [(0.0, "#5A3A0C"), (0.35, "#A8701A"), (0.62, "#E6AE2E"), (0.85, "#FFD86A"), (1.0, "#FFF4C4")]
def gold_px(px):
    """Metallic gold by luminance: the pack's per-voxel jitter and baked shading survive as gold shading;
    navy eyes and glints stay. Contrast is stretched so the gold has deep shadows and bright speculars."""
    rgb = px[..., :3]; l = lum(rgb); hsv = rgb_to_hsv(rgb)
    navy = (rgb[..., 2] > rgb[..., 0] * 1.4) & (hsv[..., 2] < 0.32)
    keep = (px[..., 3] < 0.5) | navy | (l < 0.06) | ((hsv[..., 1] < 0.04) & (l > 0.93))
    m = ~keep
    if not m.any():
        return px.copy()
    lo, hi = np.percentile(l[m], 3), np.percentile(l[m], 97)
    t = np.clip((l - lo) / max(hi - lo, 1e-3), 0, 1) ** 0.85
    xs = [a for a, _ in GOLD_RAMP]; cols = np.array([hex_to_rgb(h) for _, h in GOLD_RAMP])
    g = np.stack([np.interp(t, xs, cols[:, k]) for k in range(3)], -1).astype(np.float32)
    out = px.copy(); out[..., :3] = np.where(keep[..., None], rgb, g)
    return out

def save_px(px, path, name):
    h, w = px.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=True); im.pixels = px.reshape(-1).tolist()
    im.filepath_raw = path; im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)

# ---------------------------------------------------------------------------------- build
def _auto_dab(mesh, info, c):
    g = "Body" if "Body" in info else sorted(info, key=lambda k: -np.prod(info[k][1] - info[k][0]))[0]
    lo, hi, ctr = info[g]
    return dict(group=g, target=(float(hi[0]), float(ctr[1]), float(ctr[2] + (hi[2] - ctr[2]) * 0.3)), axis=(1, 0, 0), colour=c["dab"],
                neon=c["rarity"] in ("Legendary", "Mythic"))

def config4(cid):
    c = S4[cid]
    w, b, h, gs = PACK4[c["src"]]
    parts = {k: ramp_of(v) for k, v in c["parts"].items()}
    cfg = dict(src=c["src"], world=w, biome=b, game_scale=gs, rarity=c["rarity"], island=c["island"], contrast=c["contrast"], sky="blue",
               default=ramp_of(c["body"]), parts=parts, accent=ramp_of(c["accent"]), white_ok=c["white_ok"],
               glint_groups=("Eyes",), dark_groups=None)
    return cfg

def build4(cid, quick=True):
    """Recolour + add-ons + dab; writes pass4/<Id>/<Id>_Base.png, _Shiny.png, _Gold.png, _roblox.json, <Id>.fbx."""
    import bpy
    c = S4[cid]; cfg = config4(cid)
    prev = bpy.context.window.scene
    safe_cleanup()
    before = _snapshot()
    try:
        sc, mesh, arm = load_blend(_pack_path(c["src"]), cid)
        mesh.name = cid; arm.name = cid + "_Armature"
        if c.get("remove"):   # pack props that do not fit a sky pet (the otter's bubble)
            dg = dominant_groups(mesh); bm = bmesh.new(); bm.from_mesh(mesh.data); bm.faces.ensure_lookup_table()
            dead = [f for f in bm.faces if all(dg[vv.index] in c["remove"] for vv in f.verts)]
            bmesh.ops.delete(bm, geom=dead, context="FACES"); bm.to_mesh(mesh.data); bm.free(); mesh.data.update()
        v = voxel_size(mesh); o = grid_origin(mesh, v); info = part_info(mesh); scale = cfg["game_scale"]
        out = P4_OUT + "/" + cid; os.makedirs(out, exist_ok=True)
        # dark pack texels (dino stripes, deep-sea spots) are recoloured too; only navy eye texels and Eyes parts stay
        cfg["dark_groups"] = tuple(g for g in info if g not in ("Eyes", "EyeL", "EyeR", "GlowEyes"))
        pats = _pattern_list(c)
        for p in pats:
            if p.get("_spots"):
                gs_ = [g for g in p["groups"] if g in info]
                p["groups"] = gs_
                if gs_:
                    lo = np.min([(info[g][0] - o) / v for g in gs_], 0); hi = np.max([(info[g][1] - o) / v for g in gs_], 0)
                    rr = max(1.2, float(np.min(hi - lo)) * 0.12)
                    p["fn"] = blobs(speckles(((lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])), 26, rr, hash(cid) % 1000))
        if c.get("soften"):
            # friendly faces (14 Dec): the pack's teeth are protruding voxels, recoloured to the ramp's light end they
            # still read as fangs. Paint the jaw and the lower-front band of the head flat in the part colour (as Gustfin
            # and Lanternfin did), so the mouth reads as a closed smile line.
            for g in ("Jaw", "Fangs", "FangsJaw"):
                if g in info:
                    pats.append(flatten([g], cfg["parts"].get(g, cfg["default"]), contrast=6.0))
            if "Head" in info:
                lo_, hi_ = _vox_bounds(info, "Head", v, o)
                zc = lo_[2] + (hi_[2] - lo_[2]) * 0.42; yc = lo_[1] + (hi_[1] - lo_[1]) * 0.45
                pats.append(region(["Head"], (lambda P, zc=zc, yc=yc: (P[:, 2] < zc) & (P[:, 1] < yc)), cfg["parts"].get("Head", cfg["default"]), 6.0))
        pats = [p for p in pats if p["groups"] and p["fn"] is not None]
        img = recolour_with_pattern(mesh, cfg["parts"], cfg["default"], cfg["accent"], cfg["contrast"], pats, cfg["dark_groups"], cfg["glint_groups"], cfg["white_ok"])
        if c["eyes"]:
            _eye_fix(mesh, img)
        if c.get("soften"):
            _soften_grin(mesh, img, cfg)
        img.name = cid + "_Base"
        base_px = read_px(img).copy()
        img.filepath_raw = out + "/" + cid + "_Base.png"; img.file_format = "PNG"; img.save()
        save_px((shiny_storm_px if c["island"] == "Storm" else shiny_px)(base_px), out + "/" + cid + "_Shiny.png", cid + "_ShinyTmp")
        save_px(gold_px(base_px), out + "/" + cid + "_Gold.png", cid + "_GoldTmp")
        arm.data.pose_position = "REST"
        jparts = []; extra = []
        for a in _recipe_addons(c, info, v, o):
            if a["kind"] == "tip":
                try:
                    cells = tip_cells(mesh, a["parent"], v, o, a["axis"], a["depth"], a.get("sign", 1), a.get("shell", False))
                except Exception:
                    continue
                if not cells:
                    continue
                extra.append(make_addon(cid + "_" + a["name"], cells, v, o, a["colour"], a["material"], arm, a["parent"], 1.06))
                bxs = merge_boxes(cells)
                for i, bx in enumerate(bxs):
                    p = roblox_part_from_box("%s_%d" % (a["name"], i + 1), a["parent"], info[a["parent"]][2], bx, v, o, scale, a["colour"], a["material"], {"note": a["note"]})
                    p["size"] = [round(s_ + 0.08 * v * scale, 3) for s_ in p["size"]]; jparts.append(p)
            else:
                extra.append(free_cube_addon(cid + "_" + a["name"], a["centres"], a["size"], v, o, a["colour"], a["material"], arm, a["parent"]))
                for i, ctr in enumerate(a["centres"]):
                    sz = a["size"][i] if isinstance(a["size"][0], (tuple, list)) else a["size"]
                    col = a["colours"][i] if a.get("colours") else a["colour"]
                    ex = {"motion": a["motion"]} if a.get("motion") else ({"note": a["note"]} if a.get("note") else None)
                    jparts.append(roblox_part_free("%s_%d" % (a["name"], i + 1), a["parent"], info[a["parent"]][2], ctr, sz, v, o, scale, col, a["material"], ex))
        d = _auto_dab(mesh, info, c)
        try:
            _, centres = add_dab(mesh, arm, d["group"], d["target"], d["axis"], d["colour"], SHAPES[c["rarity"]])
            cells = [tuple(int(math.floor((p[k] - o[k]) / v)) for k in range(3)) for p in centres]
            for i, bx in enumerate(merge_boxes(cells)):
                jparts.append(roblox_part_from_box("PaintDab_%d" % (i + 1), d["group"], info[d["group"]][2], bx, v, o, scale, d["colour"], "Neon" if d["neon"] else "SmoothPlastic"))
            if d["neon"]:
                arm.data.pose_position = "REST"
                extra.append(make_addon(cid + "_PaintDabGlow", cells, v, o, d["colour"], "Neon", arm, d["group"], 1.08))
        except Exception as e:
            print("dab failed", cid, e)
        arm.data.pose_position = "POSE"
        clips = [t.name for t in arm.animation_data.nla_tracks] if arm.animation_data else []
        tgt = TARGET_H4[c["rarity"]]; w, b, h, gs = PACK4[c["src"]]
        meta = dict(id=cid, displayName=c["name"], templateAnimal=c["src"], textureFile=cid + "_Base.png",
                    variantTextures={"Shiny": cid + "_Shiny.png", "Gold": cid + "_Gold.png"},
                    scaleVsBlender=scale, voxelStuds=round(v * scale, 4), templateHeightStuds=h, templateGameScale=gs,
                    targetTemplateHeightStuds=tgt, suggestedTemplateScale=round(gs * tgt / h, 4),
                    scaleNote="Weld the parts at the template's default scale (offsets below), then ScaleTo(suggestedTemplateScale); the game multiplies by Rarities.scale.",
                    note="offset is in studs from the parent MeshPart's CFrame (its bounding-box centre) at the template's default size, in Roblox axes (-Z forward, +Y up); sizes are Roblox X,Y,Z studs.",
                    island=c["island"], rarity=c["rarity"], movement=c["movement"], petTrait=c["trait"], brief=c["brief"], animations=clips,
                    parts=jparts, attachments=[])
        if c.get("remove"):
            meta["hideTemplateParts"] = list(c["remove"])   # atlas-swap route: hide these MeshParts on the pack template
        if c["recipe"].get("aura"):
            meta["aura"] = AURA[c["recipe"]["aura"]]
        if c.get("evolves"):
            meta["evolves"] = dict(base=c["evolves"][0], tier=c["evolves"][1])
        write_json(out + "/" + cid + "_roblox.json", meta)
        export_fbx4(cid, sc, arm, [mesh] + extra, out)
        objs = [mesh, arm] + extra
        pivot = build_stage(objs, 512 if quick else 1024, 16 if quick else 32, sky="blue")
        tris = sum(len(p.vertices) - 2 for p in mesh.data.polygons)
        print(cid, "tris", tris, "parts", len(jparts), "clips", clips)
        return dict(tris=tris, parts=len(jparts), clips=clips)
    finally:
        after = _snapshot()
        _MINE.clear(); _MINE.update({k: after[k] - before[k] for k in after})
        bpy.context.window.scene = prev

def export_fbx4(cid, sc, arm, meshes, out):
    """FBX with the armature, skinned body, add-on meshes and the pack's six clips as takes (NLA strips on this armature only)."""
    import bpy
    prev = bpy.context.window.scene
    bpy.context.window.scene = sc
    try:
        for o in sc.objects:
            o.select_set(False)
        for m in meshes:
            m.select_set(True)
        arm.select_set(True); sc.view_layers[0].objects.active = arm; sc.render.fps = 30
        muted = []
        if arm.animation_data:
            arm.animation_data.action = None
            for t in arm.animation_data.nla_tracks:   # the pack ships its clips as muted NLA tracks; the exporter skips muted ones
                muted.append((t, t.mute)); t.mute = False
        bpy.ops.export_scene.fbx(filepath=out + "/" + cid + ".fbx", use_selection=True, object_types={"ARMATURE", "MESH"},
                                 axis_forward="Z", axis_up="Y", add_leaf_bones=False, bake_anim=True, bake_anim_use_all_actions=False,
                                 bake_anim_use_nla_strips=True, path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE")
        for t, m in muted:
            t.mute = m
        for pb in arm.pose.bones:   # the bake leaves the last baked frame on the bones; back to the rest pose for renders
            pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)
        bpy.context.view_layer.update()
    finally:
        bpy.context.window.scene = prev

def render4(cid, size=512, turn=384, samples=16):
    """Hero (size) and an 8-frame turntable sheet (turn px per frame) into renders_local/pass4/<Id>/."""
    import bpy
    prev = bpy.context.window.scene
    sc = bpy.data.scenes["SAT_" + cid]; bpy.context.window.scene = sc
    out = P4_RENDERS + "/" + cid; os.makedirs(out, exist_ok=True)
    licence_guard(ROOT + "/creatures/Wild Lands/", out)
    try:
        try:
            sc.eevee.taa_render_samples = samples
        except Exception:
            pass
        pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot"))
        sc.render.resolution_x = sc.render.resolution_y = size
        pivot.rotation_euler[2] = 0; bpy.context.view_layer.update()
        render_to(out + "/%s_hero.png" % cid)
        sc.render.resolution_x = sc.render.resolution_y = turn
        files = []
        for i in range(8):
            pivot.rotation_euler[2] = math.radians(45 * i); bpy.context.view_layer.update()
            f = out + "/%s_turn_%d.png" % (cid, i); render_to(f); files.append(f)
        pivot.rotation_euler[2] = 0
        contact_sheet(files, out + "/%s_sheet.png" % cid, turn)
    finally:
        bpy.context.window.scene = prev
    return out

def swap_atlas(cid, which):
    """Swap the scene's atlas pixels for the Shiny or Gold atlas (for variant renders)."""
    import bpy
    sc = bpy.data.scenes["SAT_" + cid]
    mesh = next(o for o in sc.objects if o.type == "MESH" and o.name == cid)
    img = atlas_of(mesh)
    f = bpy.data.images.load(P4_OUT + "/%s/%s_%s.png" % (cid, cid, which)); px = read_px(f)
    write_px(img, px); bpy.data.images.remove(f)

def render_variant(cid, which, size=512, samples=16):
    import bpy
    prev = bpy.context.window.scene
    sc = bpy.data.scenes["SAT_" + cid]; bpy.context.window.scene = sc
    out = P4_RENDERS + "/" + cid
    try:
        swap_atlas(cid, which)
        sc.render.resolution_x = sc.render.resolution_y = size
        pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot")); pivot.rotation_euler[2] = 0; bpy.context.view_layer.update()
        render_to(out + "/%s_%s.png" % (cid, which.lower()))
        swap_atlas(cid, "Base")
    finally:
        bpy.context.window.scene = prev


# ---------------------------------------------------------------------------------- fuse tiers for live pets (runtime add-ons)
PACK4.update({"Bunny": ("Wild Lands", "Sunny Meadow", 3.22, 2.0), "Fox": ("Wild Lands", "Sunny Meadow", 3.6, 2.0),
              "Penguin": ("Wild Lands", "Frost Peaks", 3.4, 2.0), "FennecFox": ("Wild Lands", "Sunbaked Dunes", 4.2, 1.91),
              "ShadowPanther": ("Wild Lands", "Misty Jungle", 5.99, 1.71), "Stag": ("Wild Lands", "Sunny Meadow", 5.12, 1.6)})
# live pet id -> (pack template, atlas under creatures/ours, tier-2 recipe, tier-3 recipe)
FUSE = {
    "PuffBun": ("Bunny", "PuffBun/PuffBun_Base.png", {"crown": ("Head", "#FFD166", 2.2), "trim": [("EarL", 2, 1, "#FFE06A"), ("EarR", 2, 1, "#FFE06A")]},
                {"crown": ("Head", "#FFD166", 2.2), "wings": ("Body", "#E3EEFB"), "halo": "Head", "aura": "meadow"}),
    "Emberbrush": ("Fox", "Emberbrush/v2/Emberbrush_Base.png", {"crown": ("Head", "#FFAA00", 2.2), "shards": ("Body", "#FF8A1E")},
                   {"crown": ("Head", "#FFAA00", 2.2), "wings": ("Body", "#FFC08A"), "halo": "Head", "aura": "meadow"}),
    "Glintpip": ("Penguin", "Glintpip/Glintpip_Base.png", {"crown": ("Head", "#7FE6FF", 2.2), "shards": ("Body", "#BFF6FF")},
                 {"crown": ("Head", "#7FE6FF", 2.2), "wings": ("Body", "#D8F4FF"), "halo": "Head", "aura": "crystal"}),
    "Sugarflick": ("FennecFox", "Sugarflick/Sugarflick_Base.png", {"crown": ("Head", "#FFF3A0", 2.2), "shards": ("Body", "#FF8FC7")},
                   {"crown": ("Head", "#FFF3A0", 2.2), "wings": ("Body", "#FFC6D9"), "halo": "Head", "aura": "candy"}),
    "Thunderpaw": ("ShadowPanther", "Thunderpaw/v2/Thunderpaw_Base.png", {"crown": ("Head", "#FFE14D", 2.2), "shards": ("Body", "#FFE14D")},
                   {"crown": ("Head", "#FFE14D", 2.2), "wings": ("Body", "#E6ECF5"), "halo": "Head", "aura": "storm"}),
    "Glimmerhorn": ("Stag", "Glimmerhorn/Glimmerhorn_Base.png", {"crown": ("Head", "#FFF1A0", 2.2), "shards": ("Body", "#FFE06A")},
                    {"crown": ("Head", "#FFF1A0", 2.2), "wings": ("Body", "#FFF6D8"), "halo": "Head", "aura": "meadow"}),
}
FUSE_SCALE = {2: 1.15, 3: 1.3}

def build_fuse(pid, tier, size=512):
    """Tier form of a live pet: the live atlas on its pack template, plus the tier's add-on parts. Writes
    pass4/fuse/<Id>_T<tier>_roblox.json (parts to weld on the live model; no new mesh or texture) and a hero render."""
    import bpy
    src, atlas, r2, r3 = FUSE[pid]; recipe = r2 if tier == 2 else r3
    cid = "%sT%d" % (pid, tier)
    prev = bpy.context.window.scene
    safe_cleanup(); before = _snapshot()
    try:
        sc, mesh, arm = load_blend(_pack_path(src), cid)
        mesh.name = cid; arm.name = cid + "_Armature"
        img = atlas_of(mesh); ap = ROOT + "/creatures/ours/" + atlas
        if os.path.exists(ap):
            f = bpy.data.images.load(ap); write_px(img, read_px(f)); bpy.data.images.remove(f)
        v = voxel_size(mesh); o = grid_origin(mesh, v); info = part_info(mesh); scale = PACK4[src][3]
        arm.data.pose_position = "REST"
        fake = dict(recipe=recipe)
        jparts = []; extra = []
        for a in _recipe_addons(fake, info, v, o):
            if a["kind"] == "tip":
                try:
                    cells = tip_cells(mesh, a["parent"], v, o, a["axis"], a["depth"], a.get("sign", 1), False)
                except Exception:
                    continue
                extra.append(make_addon(cid + "_" + a["name"], cells, v, o, a["colour"], a["material"], arm, a["parent"], 1.06))
                for i, bx in enumerate(merge_boxes(cells)):
                    jparts.append(roblox_part_from_box("Fuse%d_%s_%d" % (tier, a["name"], i + 1), a["parent"], info[a["parent"]][2], bx, v, o, scale, a["colour"], a["material"], {"note": a["note"]}))
            else:
                extra.append(free_cube_addon(cid + "_" + a["name"], a["centres"], a["size"], v, o, a["colour"], a["material"], arm, a["parent"]))
                for i, ctr in enumerate(a["centres"]):
                    sz = a["size"][i] if isinstance(a["size"][0], (tuple, list)) else a["size"]
                    ex = {"motion": a["motion"]} if a.get("motion") else ({"note": a["note"]} if a.get("note") else None)
                    jparts.append(roblox_part_free("Fuse%d_%s_%d" % (tier, a["name"], i + 1), a["parent"], info[a["parent"]][2], ctr, sz, v, o, scale, a["colour"], a["material"], ex))
        arm.data.pose_position = "POSE"
        out = P4_OUT + "/fuse"; os.makedirs(out, exist_ok=True)
        meta = dict(id=cid, livePet=pid, tier=tier, templateAnimal=src, scaleMultiplier=FUSE_SCALE[tier],
                    note="Weld these parts onto the live pet model (offsets in studs from the parent MeshPart centre at the template's default size, Roblox axes), then apply the pet's usual ScaleTo times scaleMultiplier. Tier 3 keeps the tier-2 crown (listed again here).",
                    parts=jparts)
        if recipe.get("aura"):
            meta["aura"] = AURA[recipe["aura"]]
        write_json(out + "/" + cid + "_roblox.json", meta)
        pivot = build_stage([mesh, arm] + extra, size, 16, sky="blue")
        rd = P4_RENDERS + "/_fuse"; os.makedirs(rd, exist_ok=True); licence_guard(ROOT + "/creatures/Wild Lands/", rd)
        render_to(rd + "/%s_hero.png" % cid)
        return len(jparts)
    finally:
        after = _snapshot(); _MINE.clear(); _MINE.update({k: after[k] - before[k] for k in after})
        bpy.context.window.scene = prev
