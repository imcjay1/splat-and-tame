"""The 17 new species for the 80-stage world (world spec 4.3) plus the Mudlet v2 lift. Blender, via MCP. Mac-only output.

exec after turntable.py, addons.py, creatures_meadow_candy.py, creatures_extra.py and creatures_crystal_storm.py:

    g = {}; [exec(open(T + f).read(), g) for f in (... , "creatures_new_species.py")]
    g["safe_build"]("Hopsprout")          # recolour + add-ons + dab, atlas and roblox.json to ours/<Id>/
    g["render_turn"]("Hopsprout")         # hero + 8 frames + sheet to renders_local/<Id>/
    g["safe_cleanup"]()                   # drops only what this build created

Differences from build()/finish() in creatures_meadow_candy.py, because the live Blender is shared with other agents:
- never calls purge_all() (it deletes every object in every scene) and never deletes actions it did not make;
- restores the user's active scene after each call;
- no FBX export (the Roblox route clones the pack template and swaps the atlas, so it is not needed).

Readability targets (docs/palettes.md R1, L* gap of 15 to the ground of every stage the species lives on):
Meadow grounds L* 64.1-67.2 (bodies at 85 or more, or 48 or less, so the lawn can rise to 70 later);
Candy 50.7-58.3 (bodies 74 or more); Crystal 93.5-96.4 (bodies 78 or less); Storm 20.4-26.1 today, bodies 70 or more
so the lawn can rise to about L* 45.
"""
import os, math, json
import numpy as np

ROOT = "/Users/cam77/Documents/Roblox/SplatAndTame/assets"
NEW_IDS = ["Hopsprout", "Pebblit", "Burrowpup", "Mossloth", "Bloomtrunk",
           "Jellybob", "Mallowseal", "Swirlpus", "Sugarsphinx",
           "Glintpip", "Spiralshell", "Lanternfin", "Geodeback",
           "Zapwing", "Rumblecrab", "Gustfin", "Thunderback"]

# template heights (studs, from _pack_docs/animals.csv) and the in-template height we want before Rarities.scale
PACK = {  # src: (world, biome, height_studs, game_scale)
    "TreeFrog": ("Wild Lands", "Misty Jungle", 3.8, 2.0), "Gecko": ("Wild Lands", "Sunbaked Dunes", 3.49, 1.94),
    "GuardDog": ("Helpers", "", 3.24, 1.4), "Sloth": ("Wild Lands", "Misty Jungle", 4.51, 1.61),
    "Elephant": ("Wild Lands", "Sunset Savanna", 13.5, 2.411), "Jellyfish": ("Deep Blue", "Glowing Trench", 23.23, 3.097),
    "Seal": ("Wild Lands", "Frost Peaks", 2.8, 2.0), "Octopus": ("Deep Blue", "Coral Reef", 30.0, 4.286),
    "SandSphinx": ("Wild Lands", "Sunbaked Dunes", 7.7, 1.54), "Penguin": ("Wild Lands", "Frost Peaks", 3.4, 2.0),
    "Nautilus": ("Deep Blue", "Lost Atlantis", 27.0, 3.429), "Anglerfish": ("Deep Blue", "Glowing Trench", 21.96, 5.357),
    "GiantIsopod": ("Deep Blue", "Glowing Trench", 47.11, 8.765), "Meganeura": ("Dino Valley", "Tar Pits", 5.76, 1.857),
    "Crab": ("Deep Blue", "Kelp Forest", 17.1, 2.4), "Barracuda": ("Deep Blue", "Sunken Ship", 24.4, 4.98),
    "Silverback": ("Wild Lands", "Misty Jungle", 8.31, 1.51), "Piglet": ("Wild Lands", "Sunny Meadow", 3.0, 2.0),
}
TARGET_H = {"Common": 3.4, "Uncommon": 3.8, "Rare": 4.0, "Epic": 5.0, "Legendary": 5.4}   # x Rarities.scale in game

def _ramp(*h):
    return list(h)

# shared ramps
CLOUD = _ramp("#E3EEFB", "#A9BFDC", "#FFFFFF")
NAVY_EYE = _ramp("#2A2340", "#1E1F2E", "#3A3458")
def _all(P):
    return np.ones(len(P), dtype=bool)

def speckles(box, n, r, seed):
    """n random blobs of radius r inside box ((x0,x1),(y0,y1),(z0,z1)) in voxel units."""
    rnd = np.random.RandomState(seed)
    return [(rnd.uniform(*box[0]), rnd.uniform(*box[1]), rnd.uniform(*box[2]), r) for _ in range(n)]

def diag_stripes(period, width):
    def fn(P):
        return ((np.floor(P[:, 0]) + np.floor(P[:, 1]) + np.floor(P[:, 2])) % period) < width
    return fn

def flatten(groups, ramp, contrast=6.0):
    """Repaint whole parts in one near-flat ramp (pack prints such as flag skulls and teeth fade into it)."""
    return dict(groups=groups, fn=_all, ramp=ramp, contrast=contrast, dark=True)


def _in(P, box):
    """box: {axis: (lo, hi)} in integer voxel cells, inclusive."""
    m = np.ones(len(P), dtype=bool)
    for ax, (lo, hi) in box.items():
        c = np.floor(P[:, ax])
        m &= (c >= lo) & (c <= hi)
    return m

def eyes(groups, pupils, glints, where=None, pupil=NAVY_EYE):
    """Friendly eyes painted by 3D cell: navy pupils with a white glint in the upper corner (style sheet 2).
    pupils, glints: lists of {axis: (lo, hi)} boxes; where: extra cell test (which face of the head)."""
    w = where or (lambda P: np.ones(len(P), dtype=bool))
    def fp(P):
        m = np.zeros(len(P), dtype=bool)
        for b in pupils:
            m |= _in(P, b)
        return m & w(P)
    def fg(P):
        m = np.zeros(len(P), dtype=bool)
        for b in glints:
            m |= _in(P, b)
        return m & w(P)
    return [dict(groups=groups, fn=fp, ramp=pupil, contrast=4.0, dark=True),
            dict(groups=groups, fn=fg, ramp=_ramp("#FFFFFF", "#F4F4FF", "#FFFFFF"), contrast=4.0, dark=True)]

def region(groups, fn, ramp, contrast=6.0):
    return dict(groups=groups, fn=fn, ramp=ramp, contrast=contrast, dark=True)

PULSE_GEODE = "Epic animated part. Each geode tip pulses: Neon brightness 1 to 1.7 and scale 1 to 1.2 about its base over 1.8 s, sine easing, tips staggered 0.25 s front to back, loop forever."
BOLT_BACK = "Epic animated part. The bolt strobes: Neon brightness 0 to 2 for 0.06 s, off 0.1 s, on 0.06 s, then dark for 1.2 to 2.5 s at random; left and right bolts offset. On each strobe shift the cubes 0.2 studs sideways for one frame so it crackles."
BLOSSOM = "Legendary part. Blossoms open and close: scale 0.8 to 1.15 over 2.4 s, sine easing, staggered 0.3 s from trunk tip to ears."

def _src_path(c):
    w, b, _, _ = PACK[c["src"]]
    return "%s/creatures/%s/%s%s/%s.blend" % (ROOT, w, (b + "/") if b else "", c["src"], c["src"])

def _meta(c, cid):
    w, b, h, gs = PACK[c["src"]]
    tgt = TARGET_H[c["rarity"]]
    return dict(templateHeightStuds=h, templateGameScale=gs, targetTemplateHeightStuds=tgt,
                suggestedTemplateScale=round(gs * tgt / h, 4),
                scaleNote="Add the parts at the template's default scale (offsets below), then ScaleTo(suggestedTemplateScale) so the in-template height is targetTemplateHeightStuds; the game multiplies by Rarities.scale.",
                brief=c.get("brief", ""), island=c["island"], rarity=c["rarity"])

N = {}   # new configs, merged into CREATURES below

# =============================================================== Meadow (Puffmeadow)
N["Hopsprout"] = dict(src="TreeFrog", rarity="Common", island="Meadow", contrast=0.75, sky="blue",
    brief="Pale spring-lime tree frog riding a little cloud tuft, two leaf sprout on its crown. Hops.",
    default=_ramp("#E4F59A", "#B2D266", "#F7FCD6"),
    parts={"ThroatSac": _ramp("#FFF3D0", "#EBD3A0", "#FFFBEA"),
           "ArmL": _ramp("#D6EE86", "#A6C858", "#F0FAC4"), "ArmR": _ramp("#D6EE86", "#A6C858", "#F0FAC4"),
           "LegL": _ramp("#D6EE86", "#A6C858", "#F0FAC4"), "LegR": _ramp("#D6EE86", "#A6C858", "#F0FAC4")},
    accent=_ramp("#FF9F6B", "#E0764A", "#FFC09A"),
    pattern=[flatten(["LeafSeat"], _ramp("#D8EAFF", "#A3C0E6", "#F6FAFF"), contrast=0.9)],
    addons=[dict(name="SproutStem", kind="free", parent="Head", centres=[(0, -3, 28.5)], size=(1.2, 1.2, 3), colour="#4FA24F", material="SmoothPlastic", note="Common cute detail"),
            dict(name="SproutLeafL", kind="free", parent="Head", centres=[(1.8, -3, 30.5)], size=(3, 1.4, 1.6), colour="#7BC96F", material="SmoothPlastic"),
            dict(name="SproutLeafR", kind="free", parent="Head", centres=[(-1.8, -3, 31)], size=(3, 1.4, 1.6), colour="#7BC96F", material="SmoothPlastic")],
    dab=dict(group="Body", target=(0.49, 0.28, 1.27), axis=(1, 0, 0), colour="#FF9F6B"))

N["Pebblit"] = dict(src="Gecko", rarity="Common", island="Meadow", contrast=0.8, sky="blue",
    dark_groups=("Body", "Head", "LegFL", "LegFR", "LegBL", "LegBR", "Tail1", "Tail2"),
    brief="Small pebble-brown gecko with moss-green speckles and a cloud puff where the pack had a flower. Dark body, so it reads below the lawn instead of above it.",
    default=_ramp("#6E625A", "#4C433E", "#A89C90"),
    parts={**{k: _ramp("#5E544D", "#433B36", "#8C8076") for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=_ramp("#E8A0B0", "#C97A8C", "#F6C8D2"),
    pattern=[dict(groups=["Body", "Head", "Tail1", "Tail2"], fn=None, ramp=_ramp("#8FD67F", "#5DAA52", "#B8EBA8"), contrast=0.9),
             flatten(["CactusFlower"], CLOUD, contrast=0.9)],
    dab=dict(group="Body", target=(0.064, 0.19, 0.84), axis=(0, 0, 1), colour="#FFD166"))
N["Pebblit"]["pattern"][0]["fn"] = blobs(speckles(((-7, 7), (-20, 22), (2, 25)), 70, 1.15, 11))

N["Burrowpup"] = dict(src="GuardDog", rarity="Uncommon", island="Meadow", contrast=0.8, sky="blue", white_ok=True,
    dark_groups=("Body", "Head", "EarL", "EarR", "LegFL", "LegFR", "LegBL", "LegBR", "Tail1", "Tail2"),
    brief="Cream pup with earthy brown patches (Uncommon pattern) and a sky-blue cloud scarf; digs when idle.",
    default=_ramp("#F6E7C8", "#D9C29A", "#FFF8EA"),
    parts={"EarL": _ramp("#9A6644", "#74492F", "#C08A62"), "EarR": _ramp("#9A6644", "#74492F", "#C08A62"),
           "Collar": _ramp("#9AD8FF", "#5DAEE6", "#DDF2FF")},
    accent=_ramp("#E8A0B0", "#C97A8C", "#F6C8D2"),
    pattern=[dict(groups=["Body", "Head", "Tail1", "LegBL", "LegFR"], fn=blobs([(6, 2, 18, 4.2), (-6, 6, 16, 3.8), (0, 5, 23.5, 4.2), (-5, -4, 21, 3.2),
                                                                             (0, -12, 32.5, 3.6), (0, 12, 15, 3.4), (3, 8, 4, 3), (-3, -5, 6, 2.6)]),
                  ramp=_ramp("#9A6644", "#74492F", "#C08A62"), contrast=0.9),
             flatten(["Collar"], _ramp("#9AD8FF", "#5DAEE6", "#DDF2FF"), contrast=1.2)],
    dab=dict(group="Body", target=(0.35, -0.12, 0.81), axis=(1, 0, 0), colour="#7BC96F"))

N["Mossloth"] = dict(src="Sloth", rarity="Rare", island="Meadow", contrast=0.8, sky="blue",
    dark_groups=("Body", "Head", "ArmL", "ArmR", "LegL", "LegR"),
    brief="Oat-cream sloth wearing a moss cap with moss growing on its back; firefly-glow claws (Rare trim).",
    default=_ramp("#EDE0C6", "#C4AE88", "#FBF4E6"),
    parts={"Head": _ramp("#FFF2DA", "#9C7A58", "#FFFBF0"), "Nightcap": _ramp("#4C9A44", "#2F6E30", "#7CC46A")},
    accent=_ramp("#E8A0B0", "#C97A8C", "#F6C8D2"),
    pattern=[dict(groups=["Body", "ArmL", "ArmR"], fn=blobs([(0, 12, 10, 5.5), (-7, 9, 15, 3.5), (7, 10, 4, 3.2), (5, 13, 15, 3), (-8, 3, 15, 2.6), (8, -2, 14, 2.4)]),
                  ramp=_ramp("#4C9A44", "#2F6E30", "#7CC46A"), contrast=0.9),
             flatten(["Nightcap"], _ramp("#4C9A44", "#2F6E30", "#7CC46A"), contrast=0.8)],
    addons=[dict(name="ClawGlowL", kind="tip", parent="ArmL", axis=1, depth=2, sign=-1, shell=False, colour="#FFE06A", material="Neon", note="glowing claws, Rare trim"),
            dict(name="ClawGlowR", kind="tip", parent="ArmR", axis=1, depth=2, sign=-1, shell=False, colour="#FFE06A", material="Neon", note="glowing claws, Rare trim")],
    dab=dict(group="Body", target=(0.813, 0.723, 0.903), axis=(1, 0, 0), colour="#FFD166"))

N["Bloomtrunk"] = dict(src="Elephant", rarity="Legendary", island="Meadow", contrast=0.8, sky="blue", white_ok=True,
    dark_groups=(),
    brief="Blossom-cream elephant with pink petal wings and a cloud halo; glowing blossoms along trunk and ears; petal aura and trail.",
    default=_ramp("#FBEFE2", "#DDC4B0", "#FFFAF2"),
    parts={"WingL": _ramp("#FFC6D9", "#F08DB0", "#FFE8F0"), "WingR": _ramp("#FFC6D9", "#F08DB0", "#FFE8F0"),
           "Halo": CLOUD},
    accent=_ramp("#FF9DB8", "#E8718F", "#FFC8D6"),
    pattern=[flatten(["Halo"], CLOUD, contrast=1.0)],
    addons=[dict(name="Blossom%d" % (i + 1), kind="free", parent=par, centres=[c], size=(2.2, 2.2, 2.2), colour=col, material="Neon", motion=BLOSSOM)
            for i, (par, c, col) in enumerate([("Trunk2", (3.4, -18, 15), "#FF9DB8"), ("Trunk1", (-3.4, -11, 21), "#FFF1A0"), ("Trunk1", (3.4, -10, 26), "#FF9DB8"),
                                               ("Head", (12.6, -2, 36), "#FF9DB8"), ("Head", (-12.6, -2, 34), "#FF9DB8"), ("Head", (12.6, -2, 28), "#FFF1A0"),
                                               ("Head", (-12.6, -2, 27), "#FFF1A0")])],
    dab=dict(group="Body", target=(1.7, 0.6, 1.0), axis=(1, 0, 0), colour="#7BC96F", neon=True),
    extra_json=dict(aura="Legendary aura: soft blossom haze. A PointLight, colour FF9DB8, brightness 1.3, range 14, pulsing 1.0 to 1.5 over 3 s; 10 Neon petal motes (0.3-stud cubes, FF9DB8 and FFF1A0) circling the body at 4 studs radius, one revolution per 7 s, each rocking 20 degrees as it falls and rises 0.5 studs.",
                    trail="Footstep trail: every footfall drops 3 petal cubes (0.25 studs, FF9DB8 and FFFFFF) that flutter down and fade over 1.5 s; every 4th step a 1.5-stud flat Neon ring of colour 7BC96F fades over 1.2 s."))

# =============================================================== Candy (Sugar Shelf)
N["Jellybob"] = dict(src="Jellyfish", rarity="Common", island="Candy", contrast=0.8, sky="blue", glint_groups=("Eyes",),
    dark_groups=("Body", "Glow", "Tent1", "Tent2", "Tent3", "Tent4", "Tent5", "Tent6", "Tent1b", "Tent2b", "Tent3b", "Tent4b", "Tent5b", "Tent6b"),
    brief="Bubblegum jelly bell with mint sprinkle spikes and lemon-cream ribbon tentacles; bobs as it hovers.",
    default=_ramp("#FFC2DD", "#EE8FBA", "#FFE6F1"),
    parts={"Glow": _ramp("#9FF2D8", "#5ED3B0", "#D2FFF0"),
           **{k: _ramp("#FFF0BE", "#EACF86", "#FFFAE2") for k in ("Tent1", "Tent2", "Tent3", "Tent4", "Tent5", "Tent6", "Tent1b", "Tent2b", "Tent3b", "Tent4b", "Tent5b", "Tent6b")}},
    accent=_ramp("#FF8FC7", "#E05FA3", "#FFC0E0"),
    pattern=[flatten(["Glow"], _ramp("#9FF2D8", "#5ED3B0", "#D2FFF0"), contrast=1.2)],
    dab=dict(group="Body", target=(3.875, 0.0, 5.6), axis=(1, 0, 0), colour="#8FF0D0"))

N["Mallowseal"] = dict(src="Seal", rarity="Uncommon", island="Candy", contrast=0.8, sky="blue", white_ok=True,
    brief="Vanilla marshmallow seal twisted with pink candy stripes (Uncommon pattern), mint flippers and a pink icing cap.",
    default=_ramp("#FFF0D8", "#E8CFA8", "#FFFAF0"),
    parts={"FlipperL": _ramp("#A8F2DA", "#6FD3B5", "#D6FFF0"), "FlipperR": _ramp("#A8F2DA", "#6FD3B5", "#D6FFF0"),
           "TailFlipper": _ramp("#A8F2DA", "#6FD3B5", "#D6FFF0")},
    accent=_ramp("#FF8FC7", "#E05FA3", "#FFC0E0"),
    pattern=[dict(groups=["BodyFront", "BodyBack"], fn=stripes(1, 5, 2), ramp=_ramp("#FFB8D8", "#F08DBB", "#FFDCEC"), contrast=0.9),
             dict(groups=["Head"], fn=lambda P: (P[:, 2] >= 21.5) | blobs([(6, -12, 20.5, 1.7), (-5, -15, 20.5, 1.6), (1, -8, 20.5, 1.7), (-9, -6, 20.5, 1.5), (10, -4, 20.5, 1.5)])(P),
                  ramp=_ramp("#FF9CCB", "#E06AA5", "#FFC8E2"), contrast=0.9)],
    dab=dict(group="BodyBack", target=(0.117, 0.467, 0.933), axis=(0, 0, 1), colour="#8FF0D0"))

_TENTS_DOWN = ("Tent3", "Tent4", "Tent5", "Tent6")
N["Swirlpus"] = dict(src="Octopus", rarity="Rare", island="Candy", contrast=0.8, sky="blue",
    brief="Mint octopus with candy-cane tentacles glowing pink at the tips (Rare trim) and a whipped-cream crown topped with a cherry.",
    default=_ramp("#A6F2D8", "#6CD3B4", "#DAFFF0"),
    parts={**{"Tent%d" % i: _ramp("#FF9CCB", "#E06AA5", "#FFC8E2") for i in range(1, 9)}, "Crown": _ramp("#FFF4E2", "#E8CFA8", "#FFFFFF")},
    accent=_ramp("#FF8FC7", "#E05FA3", "#FFC0E0"),
    pattern=[dict(groups=["Tent%d" % i for i in range(1, 9)], fn=diag_stripes(6, 3), ramp=_ramp("#FFF4E2", "#EBD3B4", "#FFFFFF"), contrast=1.0, dark=True),
             dict(groups=["Tent%d" % i for i in range(1, 9)], fn=lambda P: ~diag_stripes(6, 3)(P), ramp=_ramp("#FF9CCB", "#E06AA5", "#FFC8E2"), contrast=1.0, dark=True),
             flatten(["Crown"], _ramp("#FFF4E2", "#E8CFA8", "#FFFFFF"), contrast=1.0)],
    addons=[dict(name="TentTip%d" % i, kind="tip", parent="Tent%d" % i, axis=ax, depth=2, sign=sg, shell=False, colour="#FF4FA8", material="Neon", note="glowing tentacle tip, Rare trim")
            for i, ax, sg in [(1, 0, -1), (2, 0, -1), (3, 2, -1), (4, 2, -1), (5, 2, -1), (6, 2, -1), (7, 0, 1), (8, 0, 1)]] +
           [dict(name="Cherry", kind="free", parent="Crown", centres=[(0, -2, 57.6)], size=(3.2, 3.2, 3.2), colour="#FF4F7A", material="SmoothPlastic"),
            dict(name="CherryStalk", kind="free", parent="Crown", centres=[(0.6, -2, 60)], size=(0.8, 0.8, 2.2), colour="#4FA24F", material="SmoothPlastic")],
    dab=dict(group="Body", target=(2.0, 0.625, 4.0), axis=(1, 0, 0), colour="#FF8FC7"))

N["Sugarsphinx"] = dict(src="SandSphinx", rarity="Legendary", island="Candy", contrast=0.85, sky="blue", white_ok=True,
    brief="Caramel sphinx in a pink-and-vanilla icing headdress with dripping icing edges and glowing mint sugar gems; sugar-sparkle aura and trail.",
    default=_ramp("#F2C98A", "#D49A55", "#FFE6BE"),
    parts={"Headdress": _ramp("#FFF2E4", "#EBC9A8", "#FFFFFF"), "ScarabCharm": _ramp("#8FF0D0", "#52C9A6", "#C4FFEC"),
           "Tail": _ramp("#E8B877", "#C48A48", "#F8D6A0")},
    accent=_ramp("#FF9CCB", "#E06AA5", "#FFC8E2"),
    pattern=[flatten(["ScarabCharm"], _ramp("#8FF0D0", "#52C9A6", "#C4FFEC"), contrast=1.2)],
    addons=[dict(name="SugarGem%d" % (i + 1), kind="free", parent=par, centres=[c], size=sz, colour=col, material="Neon", note="Legendary gem")
            for i, (par, c, sz, col) in enumerate([("Headdress", (0, -10.6, 28), (3, 1, 3), "#8FF0D0"), ("ScarabCharm", (0, -12.6, 8.5), (3, 1, 3), "#FF8FC7"),
                                                   ("Headdress", (11.6, -4, 20), (1, 2, 2), "#8FF0D0"), ("Headdress", (-11.6, -4, 20), (1, 2, 2), "#8FF0D0")])] +
           [dict(name="IcingDrip%d" % (i + 1), kind="free", parent="Headdress", centres=[c], size=sz, colour="#FFF6EC", material="SmoothPlastic")
            for i, (c, sz) in enumerate([((11.5, -8, 12.5), (1, 1, 3)), ((11.5, -2, 13), (1, 1, 2)), ((-11.5, -8, 12.5), (1, 1, 3)), ((-11.5, -2, 13), (1, 1, 2)),
                                         ((6, -10.5, 15.5), (1, 1, 2)), ((-6, -10.5, 15.5), (1, 1, 2))])],
    dab=dict(group="Body", target=(1.47, 1.18, 1.47), axis=(1, 0, 0), colour="#FF8FC7", neon=True),
    extra_json=dict(aura="Legendary aura: sugar sparkle. A PointLight, colour FF8FC7, brightness 1.4, range 16, pulsing 1.1 to 1.6 over 3 s; 12 Neon sugar crystals (0.3-stud cubes, FFF1A8, 8FF0D0 and FF8FC7) orbiting at 4.5 studs radius, one revolution per 6 s, twinkling (brightness 0.5 to 1.5 at random).",
                    trail="Footstep trail: each footfall leaves a 1.8-stud flat Neon sprinkle ring (colour FF8FC7, 0.12 studs thick) that fades over 1.5 s, with 4 sprinkle cubes (FFF1A8, 8FF0D0) hopping outward 0.8 studs."))

# =============================================================== Crystal (Glassreach)
N["Glintpip"] = dict(src="Penguin", rarity="Common", island="Crystal", contrast=0.8, sky="blue", white_ok=True, glint_groups=(),
    dark_groups=("Body", "FlipperL", "FlipperR"),
    brief="Ice-blue penguin with a frost-white belly and a lilac scarf pinned with a crystal glint (the paint dab). Glassreach's first Common.",
    default=_ramp("#6FB4EE", "#3F82C8", "#EAF4FF"),
    parts={"Scarf": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), "FootL": _ramp("#9AD8FF", "#5DAEE6", "#CDEBFF"), "FootR": _ramp("#9AD8FF", "#5DAEE6", "#CDEBFF"),
           "Head": _ramp("#6FB4EE", "#3F82C8", "#EAF4FF")},
    accent=_ramp("#9AD8FF", "#5DAEE6", "#CDEBFF"),
    pattern=[flatten(["Scarf"], _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), contrast=1.0)],
    dab=dict(group="Scarf", target=(0.18, -0.67, 0.55), axis=(0, -1, 0), colour="#7FE6FF"))

N["Spiralshell"] = dict(src="Nautilus", rarity="Common", island="Crystal", contrast=0.8, sky="blue", glint_groups=(),
    dark_groups=("Body", "Jaw", "Tent1", "Tent2", "Tent3", "Tent4", "Tent5", "Tent6", "Tent7", "Tent8"),
    brief="Lilac ice-shell nautilus with frost-white studs and pale aqua tentacles; floats with a slow bob.",
    default=_ramp("#B9A4F0", "#8A72D8", "#E2D8FF"),
    parts={**{"Tent%d" % i: _ramp("#9FDCF8", "#62AEDE", "#D4F2FF") for i in range(1, 9)}, "Jaw": _ramp("#9FDCF8", "#62AEDE", "#D4F2FF"),
           "Gems": _ramp("#EAF6FF", "#A8D4F0", "#FFFFFF")},
    accent=_ramp("#9AD8FF", "#5DAEE6", "#CDEBFF"),
    pattern=[dict(groups=["Body"], fn=lambda P: P[:, 1] < -9, ramp=_ramp("#9FDCF8", "#62AEDE", "#D4F2FF"), contrast=0.9, dark=True),
             flatten(["Gems"], _ramp("#EAF6FF", "#A8D4F0", "#FFFFFF"), contrast=1.2),
             flatten(["Eyes"], NAVY_EYE, contrast=3.0)],
    dab=dict(group="Body", target=(2.0, 1.25, 5.6), axis=(1, 0, 0), colour="#7FE6FF"))

N["Lanternfin"] = dict(src="Anglerfish", rarity="Rare", island="Crystal", contrast=0.8, sky="blue", glint_groups=(),
    dark_groups=("Body", "Jaw", "Tail1", "Tail2", "FinL", "FinR", "Dorsal", "Lure1", "Lure2", "Spinner"),
    brief="Periwinkle sky-angler with lilac fins, ice-shard dorsal spines and a glowing crystal lantern lure (Rare trim).",
    default=_ramp("#6F8FE8", "#4A62C0", "#B4C6FF"),
    parts={"Tail1": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), "Tail2": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"),
           "FinL": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), "FinR": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"),
           "Dorsal": _ramp("#9AD8FF", "#5DAEE6", "#E6F6FF"), "Lure1": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), "Lure2": _ramp("#C9B6FF", "#9680E0", "#E6DCFF"),
           "Spinner": _ramp("#D8FAFF", "#8FE0F0", "#FFFFFF")},
    accent=_ramp("#9AD8FF", "#5DAEE6", "#CDEBFF"),
    pattern=[flatten(["Jaw"], _ramp("#5A78D8", "#4A62C0", "#7A94E6"), contrast=6.0),
             flatten(["Eyes"], NAVY_EYE, contrast=3.0)],
    addons=[dict(name="LanternGlow", kind="tip", parent="Spinner", axis=1, depth=99, sign=-1, shell=True, colour="#BFF6FF", material="Neon", grow=1.08, note="glowing lantern lure, Rare trim"),
            dict(name="DorsalGlow", kind="tip", parent="Dorsal", axis=2, depth=3, shell=False, colour="#7FE6FF", material="Neon", note="glowing ice-shard tips, Rare trim")],
    dab=dict(group="Body", target=(1.1, 0.4, 1.5), axis=(1, 0, 0), colour="#C9B6FF"))

N["Geodeback"] = dict(src="GiantIsopod", rarity="Epic", island="Crystal", contrast=0.8, sky="blue", glint_groups=(),
    dark_groups=("Body", "Head", "Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R", "PincerL", "PincerR", "AntennaL", "AntennaR"),
    brief="Lilac-stone sky isopod whose back splits into pink and lilac geodes that pulse (Epic animated part).",
    default=_ramp("#8C80B5", "#5F558A", "#BDB3DE"),
    parts={**{k: _ramp("#6F64A0", "#4A4278", "#9C92C8") for k in ("Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R", "PincerL", "PincerR", "AntennaL", "AntennaR")},
           "Crystals": _ramp("#F2A6E6", "#C870C0", "#FFD6F6"), "Head": _ramp("#9C90C4", "#6A5F98", "#C8BEE6")},
    accent=_ramp("#C9B6FF", "#9680E0", "#E6DCFF"),
    addons=[dict(name="GeodeTip", kind="tip", parent="Crystals", axis=2, depth=3, shell=False, colour="#FFB0EE", material="Neon", note=PULSE_GEODE)],
    dab=dict(group="Body", target=(2.125, 0.625, 2.75), axis=(1, 0, 0), colour="#7FE6FF"))

# =============================================================== Storm (Thunderhead) -- light bodies, L* 70 or more
N["Zapwing"] = dict(src="Meganeura", rarity="Common", island="Storm", contrast=0.8, sky="blue", glint_groups=("Eyes",),
    dark_groups=("Body", "Head", "Tail1", "Tail2", "Jaw", "LegL", "LegR", "WingL", "WingR", "Wing2L", "Wing2R"),
    brief="Pale storm-teal dragonfly with cloud-white wings veined in electric yellow; darts through the sky.",
    default=_ramp("#BFEFF2", "#7FC9D6", "#E8FDFF"),
    parts={**{k: _ramp("#EEF3FA", "#FFD23A", "#FFFFFF") for k in ("WingL", "WingR", "Wing2L", "Wing2R")},
           "Jaw": _ramp("#8AA0BA", "#5B6E86", "#B4C4D6"), "LegL": _ramp("#8AA0BA", "#5B6E86", "#B4C4D6"), "LegR": _ramp("#8AA0BA", "#5B6E86", "#B4C4D6")},
    accent=_ramp("#FFE14D", "#E0B826", "#FFF0A0"),
    pattern=[flatten(["Eyes"], NAVY_EYE, contrast=3.0)],
    dab=dict(group="Body", target=(0.7, -0.3, 1.6), axis=(1, 0, 0), colour="#FFE14D"))

N["Rumblecrab"] = dict(src="Crab", rarity="Common", island="Storm", contrast=0.8, sky="blue",
    dark_groups=("Body", "ClawL", "ClawR", "Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R", "Garden"),
    brief="Pale storm-slate crab with teal claws, carrying a little thundercloud on its back.",
    default=_ramp("#B4C5DA", "#7A90AE", "#DCE6F2"),
    parts={"ClawL": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), "ClawR": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"),
           **{k: _ramp("#8EA2BE", "#62769A", "#BCCCE0") for k in ("Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R")},
           "Garden": _ramp("#E6ECF5", "#9CA8BA", "#FFFFFF")},
    accent=_ramp("#FFE14D", "#E0B826", "#FFF0A0"),
    pattern=[dict(groups=["Garden"], fn=lambda P: P[:, 2] < 50, ramp=_ramp("#E6ECF5", "#9CA8BA", "#FFFFFF"), contrast=1.0, dark=True),
             dict(groups=["Garden"], fn=lambda P: P[:, 2] >= 50, ramp=_ramp("#FFE14D", "#E0B826", "#FFF0A0"), contrast=1.0, dark=True)],
    dab=dict(group="Body", target=(2.25, 0.625, 2.75), axis=(1, 0, 0), colour="#FFE14D"))

N["Gustfin"] = dict(src="Barracuda", rarity="Uncommon", island="Storm", contrast=0.8, sky="blue",
    dark_groups=("Body", "Head", "Jaw", "Tail1", "Tail2", "Tail3", "FinL", "FinR", "Dorsal", "Flag"),
    brief="Sky-silver barracuda streaked with teal wind lines (Uncommon pattern), teal fins and a teal wind-sock pennant; flies.",
    default=_ramp("#C8D8EA", "#8FA6C4", "#EEF4FB"),
    parts={"FinL": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), "FinR": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"),
           "Dorsal": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), "Tail3": _ramp("#3FE0D0", "#22B0A5", "#9CF5EC")},
    accent=_ramp("#5B6E86", "#3C4A5C", "#8AA0BA"),
    pattern=[dict(groups=["Body", "Head", "Tail1", "Tail2"], fn=lambda P: (np.floor(P[:, 2]) % 7 == 3) & (np.abs(P[:, 0]) > 6), ramp=_ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), contrast=1.2, dark=True),
             flatten(["Flag"], _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), contrast=6.0),
             flatten(["Jaw"], _ramp("#C8D8EA", "#AFC2D8", "#DDE8F4"), contrast=6.0)],
    dab=dict(group="Body", target=(1.2, 0.4, 1.8), axis=(1, 0, 0), colour="#FFE14D"))

N["Thunderback"] = dict(src="Silverback", rarity="Epic", island="Storm", contrast=0.8, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Head", "ArmL", "ArmR", "LegL", "LegR", "HandL", "HandR", "LeafCrown"),
    brief="Light storm-silver gorilla with slate hands and a thundercloud cap; yellow lightning crackles down its back (Epic animated part).",
    default=_ramp("#B8C6D8", "#8396B0", "#E2EAF4"),
    parts={"HandL": _ramp("#5B6E86", "#3C4A5C", "#8AA0BA"), "HandR": _ramp("#5B6E86", "#3C4A5C", "#8AA0BA"),
           "LeafCrown": _ramp("#E6ECF5", "#9CA8BA", "#FFFFFF"), "Head": _ramp("#C6D2E2", "#8396B0", "#EEF3FA")},
    accent=_ramp("#3FE0D0", "#22B0A5", "#9CF5EC"),
    pattern=[flatten(["LeafCrown"], _ramp("#E6ECF5", "#9CA8BA", "#FFFFFF"), contrast=0.9)],
    addons=[dict(name="BackBolt%s" % n, kind="free", parent="Body", centres=[(sx * 3, 16.6, 26), (sx * 1, 16.6, 23), (sx * 3, 16.6, 20), (sx * 1, 16.6, 17), (sx * 3, 16.6, 14)],
                 size=(1.6, 0.8, 2.4), colour="#FFE14D", material="Neon", motion=BOLT_BACK) for n, sx in (("L", 1), ("R", -1))],
    dab=dict(group="Body", target=(2.1, 1.46, 2.9), axis=(1, 0, 0), colour="#3FE0D0"))

# =============================================================== Mudlet v2: lift to L* 86 so Meadow lawns can sit at L* 70
# Built as "MudletV2" so the approved v1 files in ours/Mudlet/ (and the live session's link to Mudlet.blend) stay untouched;
# The outputs are then moved to ours/Mudlet/v2/ with the id and file names set back to Mudlet (see NEW_SPECIES.md).
N["MudletV2"] = dict(CREATURES["Mudlet"], default=_ramp("#FFCAD3", "#F29CAC", "#FFE6EA"),
    parts={"EarL": _ramp("#FFB6C4", "#E68498", "#FFD8E0"), "EarR": _ramp("#FFB6C4", "#E68498", "#FFD8E0"),
           **{k: _ramp("#FFBCC8", "#E68498", "#FFDCE3") for k in ("LegFL", "LegFR", "LegBL", "LegBR")}, "Tail": _ramp("#FFB6C4", "#E68498", "#FFD8E0")},
    accent=_ramp("#FF8F9F", "#E06A7C", "#FFB5BF"),
    pattern=dict(CREATURES["Mudlet"]["pattern"], ramp=_ramp("#5DB35A", "#3F8A3F", "#8FD67F")),
    brief="Mudlet v2: same piglet and moss patches, body lifted from #FFA3A8 (L* 76) to #FFCAD3 (L* 86); patches deepened so they still read.")

# =============================================================== round 2 (after the first look at the heroes)
# faces: pack eyes that were angry, slanted, hidden or patched are repainted as friendly navy eyes; teeth painted over.
_W = lambda: _ramp("#FFFFFF", "#F4F4FF", "#FFFFFF")

# Pebblit: more speckles, pale ring round the eyes so navy reads on the dark body
N["Pebblit"]["pattern"][0]["fn"] = blobs(speckles(((-7, 7), (-20, 22), (2, 25)), 120, 1.3, 11))
N["Pebblit"]["pattern"] += [region(["Head"], lambda P: (P[:, 1] < -17) & (_in(P, {0: (-8, -4), 2: (13, 18)}) | _in(P, {0: (3, 7), 2: (13, 18)})),
                                   _ramp("#E2D8CC", "#C4B8A8", "#F2ECE4"), 1.5)] + \
                            eyes(["Head"], [{0: (-7, -5), 2: (14, 17)}, {0: (4, 6), 2: (14, 17)}], [{0: (-7, -7), 2: (17, 17)}, {0: (4, 4), 2: (17, 17)}],
                                 where=lambda P: P[:, 1] < -17)

# Mossloth: the pack's green moss pixels are the "accent", so the accent is moss, not pink; claws one layer (fewer parts)
N["Mossloth"]["accent"] = _ramp("#4C9A44", "#2F6E30", "#7CC46A")
for a in N["Mossloth"]["addons"]:
    a["depth"] = 1

# Bloomtrunk: a bluer, more shaded cloud halo so it reads as cloud, not a white egg
N["Bloomtrunk"]["parts"]["Halo"] = _ramp("#CFE2FA", "#8FAEDA", "#F4F9FF")
N["Bloomtrunk"]["pattern"] = [flatten(["Halo"], _ramp("#CFE2FA", "#8FAEDA", "#F4F9FF"), contrast=0.6)]

# Jellybob: friendly face under the bell, fangs repainted as pink icing drips, white streaks recoloured too
N["Jellybob"]["white_ok"] = True
N["Jellybob"]["parts"]["Eyes"] = _ramp("#FFC2DD", "#EE8FBA", "#FFE6F1")
N["Jellybob"]["pattern"] = [flatten(["Glow"], _ramp("#9FF2D8", "#5ED3B0", "#D2FFF0"), contrast=1.2),
                            region(["Body"], lambda P: (P[:, 2] < 30) & (P[:, 1] < -10), _ramp("#FFD6EA", "#F2A8CC", "#FFF0F7"), 2.0),
                            region(["Body", "Eyes"], lambda P: (P[:, 2] >= 30) & (P[:, 2] < 38) & (P[:, 1] < -12), _ramp("#F5A8CC", "#E58AB4", "#FFC2DD"), 3.0)] + \
                           eyes(["Eyes", "Body"], [{0: (-11, -7), 2: (30, 34)}, {0: (6, 10), 2: (30, 34)}], [{0: (-11, -10), 2: (34, 34)}, {0: (6, 7), 2: (34, 34)}],
                                where=lambda P: P[:, 1] < -12)

# Swirlpus: one-layer glowing tips (fewer parts)
for a in N["Swirlpus"]["addons"]:
    if a["kind"] == "tip":
        a["depth"] = 1

# Sugarsphinx: pink and vanilla icing bands on the headdress
N["Sugarsphinx"]["pattern"] = [flatten(["ScarabCharm"], _ramp("#8FF0D0", "#52C9A6", "#C4FFEC"), contrast=1.2),
                               dict(groups=["Headdress"], fn=stripes(2, 4, 2), ramp=_ramp("#FF9CCB", "#E06AA5", "#FFC8E2"), contrast=1.0, dark=True)]

# Glintpip: head recoloured too; navy pupils in the white frost mask; lilac beak
N["Glintpip"]["dark_groups"] = ("Body", "Head", "FlipperL", "FlipperR")
N["Glintpip"]["accent"] = _ramp("#C9B6FF", "#9680E0", "#E6DCFF")
N["Glintpip"]["pattern"] = [flatten(["Scarf"], _ramp("#C9B6FF", "#9680E0", "#E6DCFF"), contrast=1.0)] + \
    eyes(["Head"], [{0: (-7, -4), 2: (16, 19)}, {0: (3, 6), 2: (16, 19)}], [{0: (-7, -6), 2: (18, 19)}, {0: (3, 4), 2: (18, 19)}], where=lambda P: P[:, 1] < -8)

# Spiralshell: round navy eyes with glints instead of the pack's slit
N["Spiralshell"]["parts"]["Eyes"] = _ramp("#9FDCF8", "#62AEDE", "#D4F2FF")
N["Spiralshell"]["pattern"] = [dict(groups=["Body"], fn=lambda P: P[:, 1] < -9, ramp=_ramp("#9FDCF8", "#62AEDE", "#D4F2FF"), contrast=0.9, dark=True),
                               flatten(["Gems"], _ramp("#EAF6FF", "#A8D4F0", "#FFFFFF"), contrast=1.2),
                               flatten(["Eyes"], _ramp("#9FDCF8", "#62AEDE", "#D4F2FF"), contrast=3.0)] + \
    eyes(["Eyes", "Body"], [{0: (-10, -7), 2: (23, 26)}, {0: (6, 9), 2: (23, 26)}], [{0: (-10, -10), 2: (25, 26)}, {0: (6, 6), 2: (25, 26)}], where=lambda P: P[:, 1] < -21)

# Lanternfin: one Neon lantern core instead of 40-odd shell boxes; glints on the eyes
N["Lanternfin"]["addons"] = [dict(name="LanternGlow", kind="free", parent="Spinner", centres=[(0, -33, 27.5)], size=(4, 4, 4), colour="#BFF6FF", material="Neon", note="glowing lantern lure, Rare trim (sits in the star-shaped lure)")]
N["Lanternfin"]["pattern"] += [dict(groups=["Eyes"], fn=lambda P: _in(P, {0: (-10, -9), 2: (20, 21)}) | _in(P, {0: (4, 5), 2: (20, 21)}), ramp=_W(), contrast=4.0, dark=True)]

# Geodeback: repaint every plate (the pack's navy texels were being kept as "eyes"), friendly face, no teeth or brows
_GB = ("Body", "Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R", "PincerL", "PincerR", "AntennaL", "AntennaR")
N["Geodeback"]["parts"]["Crystals"] = _ramp("#E98AE0", "#B65AB8", "#FFC8F4")
N["Geodeback"]["pattern"] = [flatten(["Body"], _ramp("#8C80B5", "#5F558A", "#BDB3DE"), contrast=1.1),
                             flatten([g for g in _GB if g != "Body"], _ramp("#6F64A0", "#4A4278", "#9C92C8"), contrast=1.1),
                             flatten(["Head"], _ramp("#9C90C4", "#6A5F98", "#C8BEE6"), contrast=1.4),
                             region(["Head"], lambda P: (P[:, 1] < -28) & _in(P, {0: (-2, 1), 2: (10, 10)}), _ramp("#4A4278", "#3A3360", "#5A5290"), 4.0)] + \
    eyes(["Head"], [{0: (-8, -5), 2: (14, 17)}, {0: (4, 7), 2: (14, 17)}], [{0: (-8, -7), 2: (16, 17)}, {0: (4, 5), 2: (16, 17)}], where=lambda P: P[:, 1] < -28)

# Zapwing: glints on the big eyes
N["Zapwing"]["pattern"] = [flatten(["Eyes"], NAVY_EYE, contrast=3.0),
                           dict(groups=["Eyes"], fn=lambda P: _in(P, {0: (-8, -7), 2: (19, 20)}) | _in(P, {0: (5, 6), 2: (19, 20)}), ramp=_W(), contrast=4.0, dark=True)]

# Rumblecrab: navy eyes with glints in the face band; storm-cloud wisps with yellow tips
N["Rumblecrab"]["pattern"] += eyes(["Body"], [{0: (-9, -4), 2: (16, 21)}, {0: (3, 8), 2: (16, 21)}], [{0: (-8, -7), 2: (19, 20)}, {0: (4, 5), 2: (19, 20)}],
                                   where=lambda P: P[:, 1] < -17)

# Gustfin: no eyepatch, no teeth, a friendly eye on each side, teal wind band where the bandana was
N["Gustfin"]["white_ok"] = True
N["Gustfin"]["accent"] = _ramp("#3FE0D0", "#22B0A5", "#9CF5EC")
N["Gustfin"]["pattern"] = [dict(groups=["Body", "Head", "Tail1", "Tail2"], fn=lambda P: (np.floor(P[:, 2]) % 7 == 3) & (np.abs(P[:, 0]) > 6) & (P[:, 2] < 22), ramp=_ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), contrast=1.2, dark=True),
                           flatten(["Flag"], _ramp("#3FE0D0", "#22B0A5", "#9CF5EC"), contrast=6.0),
                           flatten(["Jaw"], _ramp("#C8D8EA", "#AFC2D8", "#DDE8F4"), contrast=6.0),
                           region(["Head"], lambda P: (P[:, 2] < 16) & (P[:, 1] < -14), _ramp("#C8D8EA", "#AFC2D8", "#DDE8F4"), 6.0),
                           region(["Head"], lambda P: (P[:, 2] >= 15) & (P[:, 2] < 23) & ((P[:, 1] < -22) | (np.abs(P[:, 0]) > 8)) & (P[:, 1] < -3), _ramp("#C8D8EA", "#8FA6C4", "#EEF4FB"), 1.2)] + \
    eyes(["Head"], [{1: (-20, -16), 2: (16, 20)}], [{1: (-20, -19), 2: (19, 20)}], where=lambda P: np.abs(P[:, 0]) > 8)

# Thunderback: moss becomes cloud wisps, friendly navy eyes, bigger back bolts
N["Thunderback"]["accent"] = _ramp("#E6ECF5", "#9CA8BA", "#FFFFFF")
N["Thunderback"]["pattern"] = [flatten(["LeafCrown"], _ramp("#E6ECF5", "#9CA8BA", "#FFFFFF"), contrast=0.9)] + \
    eyes(["Head"], [{0: (-5, -3), 2: (21, 23)}, {0: (2, 4), 2: (21, 23)}], [{0: (-5, -5), 2: (23, 23)}, {0: (2, 2), 2: (23, 23)}], where=lambda P: P[:, 1] < -14)
N["Thunderback"]["addons"] = [dict(name="BackBolt%s" % n, kind="free", parent="Body", centres=[(sx * 3.5, 16.8, 27), (sx * 1.5, 16.8, 23.5), (sx * 3.5, 16.8, 20), (sx * 1.5, 16.8, 16.5), (sx * 3.5, 16.8, 13)],
                                   size=(2.4, 1.2, 3.6), colour="#FFE14D", material="Neon", motion=BOLT_BACK) for n, sx in (("L", 1), ("R", -1))]

# round 3: sloth eyes, Gustfin white flag print and teeth (they were kept as "eye glints"), Thunderback bluer with bolts on the sloped back
N["Mossloth"]["pattern"] += eyes(["Head"], [{0: (-5, -3), 2: (15, 17)}, {0: (2, 4), 2: (15, 17)}], [{0: (-5, -5), 2: (17, 17)}, {0: (2, 2), 2: (17, 17)}], where=lambda P: P[:, 1] < -11)
N["Gustfin"]["glint_groups"] = ()
N["Rumblecrab"]["glint_groups"] = ()
N["Thunderback"]["default"] = _ramp("#AFC0D8", "#7A8EAE", "#DCE6F2")
N["Thunderback"]["parts"]["Head"] = _ramp("#BCCADE", "#7A8EAE", "#E6EDF6")
N["Thunderback"]["addons"] = [dict(name="BackBolt%s" % n, kind="free", parent="Body",
                                   centres=[(sx * 5.5, 4.5, 23), (sx * 3.5, 7, 21), (sx * 5.5, 9.5, 19.5), (sx * 3.5, 12, 17.5), (sx * 5.5, 14, 15.5)],
                                   size=(2.2, 2.2, 2.6), colour="#FFE14D", material="Neon", motion=BOLT_BACK) for n, sx in (("L", 1), ("R", -1))]

for _k, _c in N.items():
    w, b, _, gs = PACK[_c["src"]]
    _c.setdefault("biome", b); _c["world"] = w; _c["game_scale"] = gs
    _c.setdefault("extra_json", {})
    _c["extra_json"] = dict(_c["extra_json"], **_meta(_c, _k))
    CREATURES[_k] = _c

# ---------------------------------------------------------------- shared-Blender-safe build and render

def _snapshot():
    cols = ("objects", "meshes", "materials", "images", "armatures", "actions", "cameras", "lights", "worlds", "scenes")
    return {c: set(getattr(bpy.data, c).keys()) for c in cols}

_MINE = {}

def safe_build(cid, quick=True):
    """build() without purge_all; remembers what it created so safe_cleanup() removes only that."""
    prev = bpy.context.window.scene
    safe_cleanup()
    before = _snapshot()
    c = CREATURES[cid]
    if c.get("world") == "Helpers":   # _src() in build() assumes world/biome/src; Helpers has no biome level
        c["biome"] = ""
    try:
        pivot = build(cid, quick=quick, clean=False)
    finally:
        after = _snapshot()
        _MINE.clear()
        _MINE.update({k: after[k] - before[k] for k in after})
        bpy.context.window.scene = prev
    return pivot

def render_turn(cid, size=1024, samples=24, hero=True, out=None):
    prev = bpy.context.window.scene
    sc = bpy.data.scenes["SAT_" + cid]
    bpy.context.window.scene = sc
    try:
        sc.render.resolution_x = sc.render.resolution_y = size
        try:
            sc.eevee.taa_render_samples = samples
        except Exception:
            pass
        pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot"))
        out = out or (ROOT + "/art-direction/renders_local/" + cid)
        licence_guard(ROOT + "/creatures/Wild Lands/", out)
        files = render_set(pivot, cid, out, size, hero=hero)
    finally:
        bpy.context.window.scene = prev
    return files

def render_hero(cid, path, size=512, samples=12):
    prev = bpy.context.window.scene
    sc = bpy.data.scenes["SAT_" + cid]
    bpy.context.window.scene = sc
    try:
        licence_guard(ROOT + "/creatures/Wild Lands/", path)
        sc.render.resolution_x = sc.render.resolution_y = size
        try:
            sc.eevee.taa_render_samples = samples
        except Exception:
            pass
        pivot = next(o for o in sc.objects if o.name.startswith("TurnPivot"))
        for k, ang in enumerate((0, 135)):
            pivot.rotation_euler[2] = math.radians(ang); bpy.context.view_layer.update()
            render_to(path.replace(".png", "_%d.png" % k))
        pivot.rotation_euler[2] = 0
    finally:
        bpy.context.window.scene = prev

def safe_cleanup():
    prev = bpy.context.window.scene
    for s in [s for s in bpy.data.scenes if s.name in _MINE.get("scenes", set())]:
        if s == prev:
            prev = None
        for o in list(s.objects):
            if o.name in _MINE.get("objects", set()):
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(s)
    for col in ("objects", "meshes", "materials", "images", "armatures", "actions", "cameras", "lights", "worlds"):
        coll = getattr(bpy.data, col)
        for n in _MINE.get(col, set()):
            d = coll.get(n)
            if d is not None:
                try:
                    coll.remove(d)
                except Exception:
                    pass
    _MINE.clear()
    if prev is not None:
        bpy.context.window.scene = prev

# ---------------------------------------------------------------- approved value fixes (11 Dec 2026), atlas-only v2s
# Same configs as v1 (same game_scale, add-ons and dab, so the v1 add-on parts stay valid); only the body ramps move.
# Built as <Id>V2 so the v1 files stay untouched, then moved to ours/<Id>/v2/ with the id set back (see NEW_SPECIES.md).
V2_IDS = ["EmberbrushV2", "VoltstripeV2", "NimbusneckV2", "ThunderpawV2"]
_SLATE_EAR = _ramp("#7F93AE", "#5B6E86", "#A9BCD4")
# Emberbrush: L* 55 -> 46 so Puffmeadow lawns (64-67) clear it strictly; same fox, a deeper ember red
CREATURES["EmberbrushV2"] = dict(CREATURES["Emberbrush"], default=_ramp("#C4401E", "#8C2A12", "#FFE8D0"),
    parts=dict(CREATURES["Emberbrush"]["parts"], EarL=_ramp("#C4401E", "#8C2A12", "#E87048"), EarR=_ramp("#C4401E", "#8C2A12", "#E87048")))
# Storm: light bodies (L* 69-75) so the Thunderhead lawn can rise to about L* 45
CREATURES["VoltstripeV2"] = dict(CREATURES["Voltstripe"], default=_ramp("#9DB3CC", "#6F86A2", "#CCDAE8"),
    parts=dict(CREATURES["Voltstripe"]["parts"], EarL=_SLATE_EAR, EarR=_SLATE_EAR))
CREATURES["NimbusneckV2"] = dict(CREATURES["Nimbusneck"], default=_ramp("#A6BCD6", "#7890B0", "#D2DEEC"),
    parts=dict(CREATURES["Nimbusneck"]["parts"], Cloud=_ramp("#A6BCD6", "#7890B0", "#D2DEEC"), Tail2=_ramp("#7890B0", "#5B6E86", "#A6BCD6"), EarL=_SLATE_EAR, EarR=_SLATE_EAR))
CREATURES["ThunderpawV2"] = dict(CREATURES["Thunderpaw"], default=_ramp("#93AACB", "#6880A4", "#C4D4E8"),
    parts=dict(CREATURES["Thunderpaw"]["parts"], **{k: _ramp("#7C94B6", "#5B6E86", "#AFC2DA") for k in ("LegFL", "LegFR", "LegBL", "LegBR")}))

# ---------------------------------------------------------------- Index icons (same look as icons.py + icons_post.py)
# icons.py loads ours/<Id>/<Id>.blend, but the copies saved by build() hold the whole shared session, so the new
# species are rebuilt from their configs instead (same model, same add-ons) and rendered with a transparent film.
ICON_NEW_VIEW = {"Zapwing": dict(az=30, elev=30), "Gustfin": dict(az=55, elev=16), "Geodeback": dict(az=35, elev=24),
                 "Rumblecrab": dict(az=30, elev=18), "Pebblit": dict(az=40, elev=18), "Mallowseal": dict(az=35, elev=18)}

def icon_raw_new(cid, size=768, atlas=None, name=None, view=None):
    """Transparent hero render to creatures/icons_local/_raw/<name>.png. atlas: optional PNG swapped into the
    atlas after the build (used for the v2 value fixes that were remapped from an uploaded atlas)."""
    name = name or cid
    raw = ROOT + "/creatures/icons_local/_raw"
    os.makedirs(raw, exist_ok=True)
    safe_build(cid)
    prev = bpy.context.window.scene
    sc = bpy.data.scenes["SAT_" + cid]
    bpy.context.window.scene = sc
    try:
        if atlas:
            mesh = next(o for o in sc.objects if o.type == "MESH" and o.name == cid)
            img = atlas_of(mesh); px = read_px(img)
            f = bpy.data.images.load(atlas); fp = read_px(f)
            m = fp[..., 3] > 0.01
            px[m] = fp[m]; write_px(img, px); bpy.data.images.remove(f)
        for o in list(sc.objects):
            if o.name.startswith("GrassDisc"):
                bpy.data.objects.remove(o, do_unlink=True)
        sc.render.film_transparent = True
        sc.render.resolution_x = sc.render.resolution_y = size
        try:
            sc.eevee.taa_render_samples = 16
        except Exception:
            pass
        h = dict(view or ICON_NEW_VIEW.get(name.replace("V2", ""), {}))
        # the scene's own camera and its track target: bpy.data.objects["Cam"] can be another scene's camera
        cam = sc.camera; foc = next(c.target for c in cam.constraints if c.type == "TRACK_TO")
        if h.get("elev"):
            dd = (cam.location - foc.location).length; a_, e_ = math.radians(h.get("az", 25)), math.radians(h["elev"])
            cam.location = foc.location + Vector((math.sin(a_) * math.cos(e_) * dd, -math.cos(a_) * math.cos(e_) * dd, math.sin(e_) * dd))
        # icons_local/ is git-ignored (assets/**/icons_local/), like the existing pack-derived icons
        render_to(raw + "/%s.png" % name)
    finally:
        bpy.context.window.scene = prev
        safe_cleanup()
