"""Crystal (Frost Peaks etc.) and Storm creatures. exec after creatures_meadow_candy.py and creatures_extra.py."""

# --- Frostnip (Uncommon, Crystal): frosty blue arctic fox with lilac frost patches
CREATURES["Frostnip"] = dict(src="ArcticFox", biome="Frost Peaks", game_scale=1.9, rarity="Uncommon", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    default=["#7EC8FF", "#4A8FE0", "#E0F4FF"],
    parts={"EarL": ["#6AB8F5", "#3E80D0", "#BFE6FF"], "EarR": ["#6AB8F5", "#3E80D0", "#BFE6FF"],
           **{k: ["#6AB8F5", "#3E80D0", "#BFE6FF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#E8FAFF", "#8FC8F0", "#FFFFFF"],
    pattern=dict(groups=["Body", "Head", "Tail1", "Tail2", "LegBL", "LegBR"],
                 fn=blobs([(-8, 0, 8, 3), (8, 3, 8, 3), (0, -4, 12, 3), (4, 6, 11, 2.5), (-5, 5, 5, 2.5), (7, -4, 5, 2.2),
                           (0, 10, 12, 3.5), (0, 12, 20, 3), (5, -10, 16, 2.5), (-5, -8, 19, 2.5), (-4, 3, 4, 2)]),
                 ramp=["#C9B6FF", "#9A85E0", "#E6DCFF"]),
    dab=dict(group="Body", target=(0.55, 0.0, 0.5), axis=(1, 0, 0), colour="#6A4DE0"))

# --- Shardhorn (Rare, Crystal): ice-blue rhino, lilac back crystals, Neon cyan trim on the horn tip and crystal tips
CREATURES["Shardhorn"] = dict(src="Rhino", biome="Sunset Savanna", game_scale=1.5, rarity="Rare", island="Crystal", contrast=0.9, sky="blue", glint_groups=("Head",),
    default=["#8CC8FF", "#5A8CE0", "#DDEBFF"],
    parts={"Crystals": ["#C9B6FF", "#8F78E0", "#E8DEFF"], "Horn": ["#E8F6FF", "#9AD8FF", "#FFFFFF"],
           "EarL": ["#7AB8F5", "#4A7CD0", "#B8DCFF"], "EarR": ["#7AB8F5", "#4A7CD0", "#B8DCFF"],
           **{k: ["#7AB8F5", "#4A7CD0", "#B8DCFF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#E8F6FF", "#9AD8FF", "#FFFFFF"],
    addons=[dict(name="HornGlow", kind="tip", parent="Horn", axis=2, depth=4, shell=False, colour="#3FE8FF", material="Neon", note="glowing horn tip, Rare"),
            dict(name="CrystalGlow", kind="tip", parent="Crystals", axis=2, depth=3, shell=False, colour="#B58CFF", material="Neon", note="glowing crystal tips, Rare")],
    dab=dict(group="Body", target=(1.6, 0.5, 2.0), axis=(1, 0, 0), colour="#6A4DE0"))

# --- Glacier (Epic, Crystal): ice-blue polar bear with five Neon ice shards along the back that pulse
PULSE = "Epic animated part. Each shard pulses: Neon brightness and scale Y swell 1 to 1.25 and back over 1.6 s (sine easing), shards staggered 0.3 s from left to right, loop forever. Base edge stays on the back, only the tip grows."
_sh = [((-8, 3, 31), (3, 3, 8), "#5FD0FF"), ((0, 8, 32), (3, 3, 10), "#B08CFF"), ((8, 3, 31), (3, 3, 8), "#5FD0FF"), ((-4, -4, 30), (2.5, 2.5, 6), "#B08CFF"), ((4, -4, 30), (2.5, 2.5, 6), "#B08CFF")]
CREATURES["Glacier"] = dict(src="PolarBear", biome="Frost Peaks", game_scale=1.5, rarity="Epic", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    default=["#7FBAFF", "#4A82E0", "#D8EEFF"],
    parts={"EarL": ["#7FB8F5", "#4A80D8", "#BFE0FF"], "EarR": ["#7FB8F5", "#4A80D8", "#BFE0FF"],
           **{k: ["#7FB8F5", "#4A80D8", "#BFE0FF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#F2FAFF", "#8FC0F0", "#FFFFFF"],
    addons=[dict(name="IceShard%d" % (i + 1), kind="free", parent="Body", centres=[c], size=sz, colour=col, material="Neon", motion=PULSE) for i, (c, sz, col) in enumerate(_sh)],
    dab=dict(group="Body", target=(1.5, 0.2, 1.6), axis=(1, 0, 0), colour="#6A4DE0"))

# --- Tundrabell (Legendary, Crystal): lilac-blue mammoth in a frost cloak, Neon ice bells hang from the tusks
BELL = "Legendary animated part. Bells swing 8 degrees either way about the tusk (hinge at the top) over 1.4 s, sine easing, and chime-flash: Neon brightness 1 to 1.6 and back on each outer swing. Alternate left and right by 0.7 s."
CREATURES["Tundrabell"] = dict(src="Mammoth", biome="Frost Peaks", dark_groups=("Body","Head","EarL","EarR","Trunk1","Trunk2","Tail","LegFL","LegFR","LegBL","LegBR"), game_scale=1.4, rarity="Legendary", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    default=["#86BCFF", "#5078E0", "#DCEBFF"],
    parts={"Trunk1": ["#6FA8F5", "#4068D0", "#B8D4FF"], "Trunk2": ["#6FA8F5", "#4068D0", "#B8D4FF"],
           **{k: ["#6FA8F5", "#4068D0", "#B8D4FF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#F2F8FF", "#A8C8F8", "#FFFFFF"],
    pattern=[dict(groups=["Body", "Head", "EarL", "EarR"], fn=lambda P: P[:, 2] >= 26, ramp=["#C9B6FF", "#8F78E0", "#E8DEFF"]),
             dict(groups=["Head"], fn=blobs([(-6, -22, 23, 2.2), (6, -22, 23, 2.2)]), ramp=["#1E2240", "#1E2240", "#2C3260"], contrast=0.1)],
    addons=[dict(name="IceBell%d" % (i + 1), kind="free", parent="Head", centres=[c], size=(3, 3, 4), colour=col, material="Neon", motion=BELL)
            for i, (c, col) in enumerate([((-12, -21, 19), "#5FD8FF"), ((12, -21, 19), "#C09AFF"), ((-12, -21, 14), "#C09AFF"), ((12, -21, 14), "#5FD8FF")])],
    dab=dict(group="Body", target=(1.83, 0.35, 2.5), axis=(1, 0, 0), colour="#6A4DE0"),
    extra_json=dict(aura="Legendary aura: a soft Neon ring of drifting snow motes around the feet (12 white and cyan 0.3-stud cubes orbiting at 3 studs radius, one revolution per 6 s, vertical bob 0.4 studs, fading in and out), plus a PointLight, colour 9AD8FF, brightness 1.2, range 14.",
                    trail="Footstep trail: each footfall leaves a 1.5-stud frost patch (flat Neon part, colour C9B6FF, 0.15 studs thick) that fades to transparent over 2 s and shrinks; every 4th patch sheds 3 ice-mote cubes that rise 1 stud."))

# --- Voltstripe (Uncommon, Storm): slate zebra with electric-yellow stripes and a teal mane
CREATURES["Voltstripe"] = dict(src="Zebra", biome="Sunset Savanna", game_scale=1.5, rarity="Uncommon", island="Storm", contrast=0.8, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "LegFL", "LegFR", "LegBL", "LegBR", "Tail1"),
    default=["#56708C", "#33475E", "#9AB4CC"],
    parts={"Mane": ["#3FE0D0", "#1FA898", "#9AF5EA"], "Tail2": ["#3FE0D0", "#1FA898", "#9AF5EA"],
           "EarL": ["#3C4A5C", "#27323F", "#6E86A0"], "EarR": ["#3C4A5C", "#27323F", "#6E86A0"]},
    accent=["#C7D8E8", "#8EA6BE", "#EAF2FA"],
    pattern=dict(groups=["Body", "LegFL", "LegFR", "LegBL", "LegBR"], fn=stripes(1, 4, 2), ramp=["#FFE14D", "#E0B21A", "#FFF29A"]),
    dab=dict(group="Body", target=(1.0, 0.15, 1.4), axis=(1, 0, 0), colour="#3FE0D0"))

# --- Nimbusneck (Rare, Storm): slate giraffe, a small cloud on its crown, Neon electric-yellow spots on neck and flank
CREATURES["Nimbusneck"] = dict(src="Giraffe", biome="Sunset Savanna", game_scale=1.2, rarity="Rare", island="Storm", contrast=0.8, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Neck", "LegFL", "LegFR", "LegBL", "LegBR", "Tail1"),
    default=["#6683A3", "#425B78", "#A9C4DE"],
    parts={"Cloud": ["#B8C8DA", "#7F95AD", "#F2F7FC"], "Tail2": ["#3FE0D0", "#1FA898", "#9AF5EA"],
           "EarL": ["#3C4A5C", "#27323F", "#6E86A0"], "EarR": ["#3C4A5C", "#27323F", "#6E86A0"]},
    accent=["#C7D8E8", "#8EA6BE", "#EAF2FA"],
    addons=[dict(name="SpotGlow%d" % (i + 1), kind="free", parent=par, centres=[c], size=(1.5, 3.5, 3.5), colour="#FFE14D", material="Neon", note="glowing spot, Rare")
            for i, (par, c) in enumerate([("Neck", (4.6, -4, 30)), ("Neck", (-4.6, -4, 35)), ("Neck", (4.6, -4, 40)), ("Body", (10.6, 3, 21)), ("Body", (-10.6, 8, 19)), ("Body", (10.6, 9, 16))])] +
           [dict(name="CrownCloud%d" % (i + 1), kind="free", parent="Head", centres=[c], size=sz, colour="#DCE6F2", material="SmoothPlastic")
            for i, (c, sz) in enumerate([((-7, -6, 67), (7, 7, 4)), ((7, -6, 67), (7, 7, 4)), ((0, 1, 69), (8, 8, 4)), ((0, -9, 70), (5, 5, 3))])],
    dab=dict(group="Body", target=(1.0, 0.2, 2.0), axis=(1, 0, 0), colour="#3FE0D0"))

# --- Thunderpaw (Epic, Storm): slate panther with teal flanks; Neon electric sparks flicker in the gaps between its paws
SPARK = "Epic animated part. Sparks flicker between the front paws and between the back paws: each cube blinks on and off at random 0.08 to 0.25 s intervals, jumps between the listed rest positions, and scales 0.6 to 1.2 with Neon brightness 1 to 1.8. Loop forever; stagger the four sparks randomly."
CREATURES["Thunderpaw"] = dict(src="ShadowPanther", biome="Misty Jungle", game_scale=1.6, rarity="Epic", island="Storm", contrast=0.35, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Head", "EarL", "EarR", "Tail1", "Tail2", "LegFL", "LegFR", "LegBL", "LegBR"),
    default=["#4E6480", "#2F4058", "#8AA6C4"],
    parts={"Tail1": ["#2FC9BA", "#1B8C82", "#7FF0E4"], "Tail2": ["#2FC9BA", "#1B8C82", "#7FF0E4"],
           **{k: ["#3F566E", "#27384C", "#7692B0"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#3FE0D0", "#1FA898", "#9AF5EA"],
    addons=[dict(name="PawSpark%d" % (i + 1), kind="free", parent=par, centres=[c], size=(2.6, 2.6, 2.6), colour="#FFE14D", material="Neon", motion=SPARK)
            for i, (par, c) in enumerate([("LegFL", (0, -9, 7)), ("LegFL", (0, -8, 2)), ("LegBL", (0, 7, 7)), ("LegBL", (0, 6, 2))])],
    dab=dict(group="Body", target=(0.9, -0.1, 1.5), axis=(1, 0, 0), colour="#FFE14D"))

# --- Stormmane (Legendary, Storm): slate lion, storm-cloud mane with Neon lightning bolts, teal wings, yellow crown disc
BOLT = "Legendary animated part. Each bolt strobes: Neon brightness 0 to 2 for 0.06 s, off 0.1 s, on 0.06 s, then dark for 1.5 to 3 s at random, left and right bolts offset. On each strobe the bolt cubes shift 0.3 studs sideways for one frame (a jitter) so it crackles."
_bolt = lambda sx: [(sx * 19.6, -10, 44), (sx * 19.6, -6, 40), (sx * 19.6, -10, 36), (sx * 19.6, -6, 32), (sx * 19.6, -10, 28)]
CREATURES["Stormmane"] = dict(src="Lion", biome="Sunset Savanna", game_scale=1.4, rarity="Legendary", island="Storm", contrast=0.85, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Head", "Mane", "Jaw", "WingL", "WingR", "Spinner", "Tail1", "LegFL", "LegFR", "LegBL", "LegBR"),
    default=["#587090", "#38486A", "#98B2D2"],
    parts={"Mane": ["#34445C", "#1E2A3C", "#7088A4"], "Spinner": ["#FFE14D", "#E0B21A", "#FFF29A"],
           "WingL": ["#3FE0D0", "#1FA898", "#9AF5EA"], "WingR": ["#3FE0D0", "#1FA898", "#9AF5EA"],
           "Tail1": ["#3FE0D0", "#1FA898", "#9AF5EA"]},
    accent=["#C7D8E8", "#8EA6BE", "#EAF2FA"],
    addons=[dict(name="Lightning%s" % n, kind="free", parent="Mane", centres=_bolt(sx), size=(2.2, 2.2, 3.2), colour="#FFE14D", material="Neon", motion=BOLT)
            for n, sx in (("L", 1), ("R", -1))],
    dab=dict(group="Body", target=(1.5, -0.9, 1.3), axis=(1, 0, 0), colour="#FFE14D"),
    extra_json=dict(aura="Legendary aura: a ring of 8 small Neon electric sparks (yellow FFE14D and teal 3FE0D0, 0.3-stud cubes) orbiting the torso at 3.5 studs radius, one revolution per 4 s, each flickering; a dark-grey Cloud ParticleEmitter (rate 6, lifetime 3 s, rises slowly) above the mane; PointLight colour 3FE0D0, brightness 1.4, range 16, flickering with each bolt strobe.",
                    trail="Footstep trail: each footfall leaves a 2-stud scorch ring (flat Neon part, colour 3FE0D0, 0.12 studs thick) that fades over 1.5 s, with a small yellow spark burst (4 cubes flying outward 1 stud and fading). Cloud wisps follow the tail at 0.4 s spacing."))

# ===== Rework round (overrides the definitions above) =====
def _eyes(xs, ylim, zlo, zhi, glint_z):
    """Two navy eyes with a 2x2 white glint in the upper outer corner; returns two patterns for the Head."""
    def navy(P):
        return (np.abs(P[:, 0]) >= xs[0]) & (np.abs(P[:, 0]) < xs[1]) & (P[:, 1] < ylim) & (P[:, 2] >= zlo) & (P[:, 2] < zhi)
    def glint(P):
        return (np.abs(P[:, 0]) >= xs[1] - 2) & (np.abs(P[:, 0]) < xs[1]) & (P[:, 1] < ylim) & (P[:, 2] >= glint_z) & (P[:, 2] < glint_z + 2)
    return [dict(groups=["Head"], fn=navy, ramp=["#1B2250", "#1B2250", "#2A3470"], contrast=0.05, dark=True),
            dict(groups=["Head"], fn=glint, ramp=["#FFFFFF", "#F4F4FF", "#FFFFFF"], contrast=0.05, dark=True)]

CREATURES["Shardhorn"] = dict(src="Rhino", dark_groups=("Head",), biome="Sunset Savanna", game_scale=1.5, rarity="Rare", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    default=["#B6A0F5", "#7F66D0", "#EFE8FF"],
    parts={"Crystals": ["#8FD4FF", "#4A9AE0", "#F2FAFF"], "Horn": ["#FFFFFF", "#CFC0FF", "#FFFFFF"],
           "EarL": ["#5A44B0", "#3B2C88", "#8F7AE0"], "EarR": ["#5A44B0", "#3B2C88", "#8F7AE0"],
           **{k: ["#6A52C0", "#43329A", "#9C88EA"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#FFFFFF", "#C9B6FF", "#FFFFFF"],
    pattern=_eyes((5, 9), -15, 19, 23, 21),
    addons=[dict(name="HornGlow", kind="tip", parent="Horn", axis=2, depth=7, shell=False, colour="#3FE8FF", material="Neon", note="glowing horn tip, Rare"),
            dict(name="CrystalGlow", kind="tip", parent="Crystals", axis=2, depth=3, shell=False, colour="#7FE6FF", material="Neon", note="glowing crystal tips, Rare")],
    dab=dict(group="Body", target=(1.6, 0.5, 2.0), axis=(1, 0, 0), colour="#3B2C88"))

_sh = [((-8, 3, 24.5), (3, 3, 8), "#FFFFFF"), ((0, 8, 25.5), (3, 3, 10), "#7FE6FF"), ((8, 3, 24.5), (3, 3, 8), "#FFFFFF"), ((-4, -4, 31.5), (2.5, 2.5, 6), "#7FE6FF"), ((4, -4, 31.5), (2.5, 2.5, 6), "#FFFFFF")]
CREATURES["Glacier"] = dict(src="PolarBear", biome="Frost Peaks", game_scale=1.5, rarity="Epic", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    default=["#2F66CC", "#1C3F96", "#8DB8FF"],
    parts={"EarL": ["#1C3F96", "#122A70", "#5A8AE0"], "EarR": ["#1C3F96", "#122A70", "#5A8AE0"],
           **{k: ["#1C3F96", "#122A70", "#5A8AE0"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#E8F4FF", "#8FB8FF", "#FFFFFF"],
    pattern=[dict(groups=["Head"], fn=lambda P: (np.abs(P[:, 0]) >= 4) & (np.abs(P[:, 0]) < 5) & (P[:, 1] < -12) & (P[:, 2] >= 23) & (P[:, 2] < 24), ramp=["#FFFFFF", "#F4F4FF", "#FFFFFF"], contrast=0.05, dark=True)],
    addons=[dict(name="IceShard%d" % (i + 1), kind="free", parent="Body", centres=[c], size=sz, colour=col, material="Neon", motion=PULSE) for i, (c, sz, col) in enumerate(_sh)],
    dab=dict(group="Body", target=(1.5, 0.2, 1.6), axis=(1, 0, 0), colour="#FFFFFF"))

BELL = "Legendary animated part. Bells swing 8 degrees either way about the tusk (hinge at the top) over 1.4 s, sine easing, and chime-flash: Neon brightness 1 to 1.6 and back on each outer swing. Alternate left and right by 0.7 s."
CREATURES["Tundrabell"] = dict(src="Mammoth", biome="Frost Peaks", game_scale=1.4, rarity="Legendary", island="Crystal", contrast=0.9, sky="blue", glint_groups=(), white_ok=True,
    dark_groups=("Trunk1", "Trunk2", "Tail", "LegFL", "LegFR", "LegBL", "LegBR"),
    default=["#F6F2FF", "#B9A6F0", "#FFFFFF"],
    parts={"Trunk1": ["#A28CEE", "#6E58C0", "#CDBEFF"], "Trunk2": ["#A28CEE", "#6E58C0", "#CDBEFF"],
           **{k: ["#9C86E8", "#6A54BC", "#C8B8FF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")},
           "EarL": ["#C9B6FF", "#8F78E0", "#E8DEFF"], "EarR": ["#C9B6FF", "#8F78E0", "#E8DEFF"]},
    accent=["#FFFFFF", "#D2C4FF", "#FFFFFF"],
    pattern=[dict(groups=["Body", "Head"], fn=lambda P: P[:, 2] >= 26, ramp=["#B79CFF", "#7F62E0", "#DCCEFF"])] + _eyes((3, 7), -14, 20, 23, 21),
    addons=[dict(name="IceBell%d" % (i + 1), kind="free", parent="Head", centres=[c], size=(3, 3, 4), colour="#FFC93C", material="Neon", motion=BELL)
            for i, c in enumerate([(-12, -21, 19), (12, -21, 19), (-12, -21, 14), (12, -21, 14)])],
    dab=dict(group="Body", target=(1.83, 0.35, 2.5), axis=(1, 0, 0), colour="#FFC93C", neon=True),
    extra_json=dict(aura="Legendary aura: a soft gold glow. A PointLight, colour FFC93C, brightness 1.6, range 16, pulsing 1.2 to 1.8 over 3 s; plus 10 small Neon gold motes (0.3-stud cubes, FFC93C and white) drifting upward around the body, each rising 3 studs over 3 s while fading, staggered.",
                    trail="Footstep trail: each footfall leaves a 1.5-stud lilac frost patch (flat Neon part, colour C9B6FF, 0.15 studs thick) that fades to transparent over 2 s, with 3 gold mote cubes rising 1 stud on every 4th patch."))

# --- Nimbusneck simplified: slate body, six large (2x2+) teal Neon spots, one white cloud puff on the crown
CREATURES["Nimbusneck"] = dict(src="Giraffe", biome="Sunset Savanna", game_scale=1.2, rarity="Rare", island="Storm", contrast=0.8, sky="blue", glint_groups=("Head",),
    dark_groups=("Body", "Neck", "LegFL", "LegFR", "LegBL", "LegBR", "Tail1"),
    default=["#6683A3", "#425B78", "#A9C4DE"],
    parts={"Cloud": ["#6683A3", "#425B78", "#A9C4DE"], "Tail2": ["#425B78", "#2E4058", "#6683A3"],
           "EarL": ["#3C4A5C", "#27323F", "#6E86A0"], "EarR": ["#3C4A5C", "#27323F", "#6E86A0"]},
    accent=["#C7D8E8", "#8EA6BE", "#EAF2FA"],
    addons=[dict(name="SpotGlow%d" % (i + 1), kind="free", parent=par, centres=[c], size=(1.5, 4, 4), colour="#3FE0D0", material="Neon", note="glowing spot, Rare")
            for i, (par, c) in enumerate([("Neck", (4.6, -4, 30)), ("Neck", (-4.6, -4, 37)), ("Body", (10.6, 3, 20)), ("Body", (-10.6, 8, 19))])] +
           [dict(name="CrownCloud1", kind="free", parent="Head", centres=[(0, 0, 68)], size=(9, 9, 6), colour="#FFFFFF", material="SmoothPlastic")],
    dab=dict(group="Body", target=(1.0, 0.2, 2.0), axis=(1, 0, 0), colour="#3FE0D0"))

# --- Stormmane reworked: lighter slate body, dark mane, bright yellow Neon lightning, teal wings, no white flecks, Neon dab
_bolt2 = lambda sx: [(sx * 19.8, -10, 46), (sx * 19.8, -6, 41), (sx * 19.8, -10, 36), (sx * 19.8, -6, 31), (sx * 19.8, -10, 26)]
CREATURES["Stormmane"] = dict(src="Lion", biome="Sunset Savanna", game_scale=1.4, rarity="Legendary", island="Storm", contrast=0.85, sky="blue", glint_groups=("Head",), white_ok=True,
    dark_groups=("Body", "Head", "Mane", "Jaw", "WingL", "WingR", "Spinner", "Tail1", "LegFL", "LegFR", "LegBL", "LegBR"),
    default=["#7E9CBE", "#566F94", "#BCD2EA"],
    parts={"Mane": ["#2E3C54", "#1A2436", "#4C6080"], "Spinner": ["#FFE14D", "#E0B21A", "#FFF29A"],
           "WingL": ["#3FE0D0", "#1FA898", "#9AF5EA"], "WingR": ["#3FE0D0", "#1FA898", "#9AF5EA"], "Tail1": ["#3FE0D0", "#1FA898", "#9AF5EA"]},
    accent=["#D6E4F2", "#9AB2CC", "#EEF5FB"],
    pattern=[dict(groups=["Mane", "Body"], fn=lambda P: P[:, 2] >= 0, ramp=["#2E3C54", "#1A2436", "#4C6080"], contrast=0.5, dark=True) ] if False else None,
    addons=[dict(name="Lightning%s" % n, kind="free", parent="Mane", centres=_bolt2(sx), size=(3, 3, 4.5), colour="#FFE14D", material="Neon", motion=BOLT)
            for n, sx in (("L", 1), ("R", -1))],
    dab=dict(group="Body", target=(1.5, -0.9, 1.3), axis=(1, 0, 0), colour="#FFE14D", neon=True),
    extra_json=CREATURES["Stormmane"]["extra_json"])
