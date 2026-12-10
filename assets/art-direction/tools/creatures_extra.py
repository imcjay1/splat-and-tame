"""Configs for the Meadow and Candy creatures beyond PuffBun and Sherbet. exec after creatures_meadow_candy.py."""

# --- Mudlet (Uncommon, Meadow): moss-green patches on pink; patches are painted into the atlas by 3D position
CREATURES["Mudlet"] = dict(src="Piglet", biome="Sunny Meadow", game_scale=2.0, rarity="Uncommon", island="Meadow", contrast=0.7, sky="blue",
    default=["#FFA3A8", "#E67C88", "#FFD0CC"],
    parts={"EarL": ["#FF8E9A", "#D96878", "#FFB5BC"], "EarR": ["#FF8E9A", "#D96878", "#FFB5BC"],
           **{k: ["#F58C98", "#D96878", "#FFB5BC"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}, "Tail": ["#FF8E9A", "#D96878", "#FFB5BC"]},
    accent=["#FF6F7F", "#D9515F", "#FF9CA6"],
    pattern=dict(groups=["Body", "Head", "LegBL", "LegBR", "EarL", "EarR"],
                 fn=blobs([(-6, 3, 12, 3.4), (6, 8, 10, 3.2), (0, 10, 14, 3.0), (-7, 9, 6, 2.6), (7, 1, 12, 2.4),
                           (6, 5, 5, 2.2), (6, -9, 17, 3.2), (-6, -7, 12, 2.6), (-8, -9, 21, 2.4), (-4, 9, 3, 2.4)]),
                 ramp=["#7BC96F", "#4FA24F", "#A9E59A"]),
    dab=dict(group="Body", target=(0.9, 0.3, 0.45), axis=(1, 0, 0), colour="#FFD166"))

# --- Emberbrush (Rare, Meadow): glowing trim as separate Neon parts on the tail tip and both ear tips
CREATURES["Emberbrush"] = dict(src="Fox", biome="Sunny Meadow", game_scale=2.0, rarity="Rare", island="Meadow", contrast=0.8, sky="blue",
    default=["#E8512E", "#A92E16", "#FFE8D0"],
    parts={**{k: ["#3A3438", "#25212A", "#5A525C"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")},
           "EarL": ["#E8512E", "#A92E16", "#FF8A5A"], "EarR": ["#E8512E", "#A92E16", "#FF8A5A"]},
    accent=["#FFB07A", "#E07A3E", "#FFE0B8"],
    pattern=[dict(groups=["Body", "Head"], fn=blobs([(0, -1, 11, 3.6), (0, 4, 11, 3.2), (0, -8, 20, 3.0), (5, 3, 10, 2.2), (-5, 3, 10, 2.2)]),
                  ramp=["#3A3438", "#25212A", "#5A525C"])],
    addons=[dict(name="TailTipGlow", kind="tip", parent="Tail2", axis=2, depth=4, shell=False, colour="#FFAA00", material="Neon", note="glowing tail tip, Rare"),
            dict(name="EarTipGlowL", kind="tip", parent="EarL", axis=2, depth=2, shell=False, colour="#FF8A1E", material="Neon", note="glowing ember ear tip, Rare"),
            dict(name="EarTipGlowR", kind="tip", parent="EarR", axis=2, depth=2, shell=False, colour="#FF8A1E", material="Neon", note="glowing ember ear tip, Rare")],
    dab=dict(group="Body", target=(0.9, 0.07, 0.56), axis=(1, 0, 0), colour="#7BC96F"))

MOTE = "Epic animated part. Drifts up 1.5 studs over 2.5 s while shrinking to 0 scale and fading to full transparency, then resets to rest. Four motes (AntlerMote1 to 4) staggered by 0.6 s, loop forever."
CREATURES["Glimmerhorn"] = dict(src="Stag", biome="Sunny Meadow", game_scale=1.6, rarity="Epic", island="Meadow", contrast=0.85, sky="blue",
    default=["#FFC531", "#E5901A", "#FFF0C4"],
    parts={"Antlers": ["#F2D27A", "#C99A3A", "#FFF3CC"], "EarL": ["#FF9A5C", "#D96A30", "#FFC08A"], "EarR": ["#FF9A5C", "#D96A30", "#FFC08A"],
           **{k: ["#F0A421", "#C0740F", "#FFD066"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#FFF4D2", "#F0B84A", "#FFFAE6"],
    addons=[dict(name="AntlerMote%d" % (n + 1), kind="free", parent="Head", centres=[c], size=(3, 3, 3), colour=col, material="Neon", motion=MOTE)
            for n, (c, col) in enumerate([((-12, -4, 36), "#FFB48A"), ((12, -4, 37), "#FFD21F"), ((-8, -4, 38), "#52E07A"), ((8, -4, 39), "#FFD21F")])],
    dab=dict(group="Body", target=(0.4, 0.1, 0.9), axis=(1, 0, 0), colour="#52C96A"))

# --- Gumdrop (Uncommon, Candy): mint body with pink stripes (pattern painted into atlas by 3D height)
CREATURES["Gumdrop"] = dict(src="Capuchin", biome="Misty Jungle", dark_groups=("Body","Head","ArmL","ArmR","LegL","LegR","Tail1","Tail2"), game_scale=1.75, rarity="Uncommon", island="Candy", contrast=0.9, sky="blue",
    default=["#8FF0D0", "#5ED3B0", "#B8FAE6"],
    parts={"Head": ["#8FF0D0", "#5ED3B0", "#FFF1D6"], "CoconutBowl": ["#FF9CCB", "#E070A8", "#FFC4E0"]},
    accent=["#B8FAE6", "#5ED3B0", "#D8FFF0"],
    pattern=[dict(groups=["ArmL", "ArmR", "Tail1", "Tail2"], fn=stripes(2, 4, 2), ramp=["#FF8FC7", "#E060A5", "#FFB8DC"], contrast=0.5),
             dict(groups=["Head"], fn=lambda P: (P[:, 1] < -9) & (P[:, 2] >= 18) & (P[:, 2] <= 19) & (np.abs(P[:, 0]) <= 2), ramp=["#3A2E3F", "#3A2E3F", "#4A3C50"], contrast=0.1)],
    dab=dict(group="Body", target=(0.55, 0.2, 0.7), axis=(1, 0, 0), colour="#FFF1A8"))

# --- Sugarflick (Rare, Candy): cream-yellow fennec, pink ears, Neon pink trim on both ear tips
CREATURES["Sugarflick"] = dict(src="FennecFox", biome="Sunbaked Dunes", game_scale=1.91, rarity="Rare", island="Candy", contrast=0.7, sky="blue",
    dark_groups=("Body", "Head", "EarL", "EarR", "LegFL", "LegFR", "LegBL", "LegBR", "Tail"),
    default=["#FFEFA8", "#E6C466", "#FFFBD2"],
    parts={"EarL": ["#FFCDE3", "#E79BC1", "#FFE0EE"], "EarR": ["#FFCDE3", "#E79BC1", "#FFE0EE"], "Canteen": ["#FFB27A", "#D98448", "#FFD2A8"],
           **{k: ["#F2D77E", "#CDA848", "#FFF0B0"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}, "Tail": ["#F7E08A", "#D6B050", "#FFF3BC"]},
    accent=["#FFC4E0", "#E88AB8", "#FFE0F0"],
    addons=[dict(name="EarTipGlowL", kind="tip", parent="EarL", axis=2, depth=3, shell=False, colour="#FF4FA8", material="Neon", note="glowing trim, Rare"),
            dict(name="EarTipGlowR", kind="tip", parent="EarR", axis=2, depth=3, shell=False, colour="#FF4FA8", material="Neon", note="glowing trim, Rare")],
    dab=dict(group="Body", target=(0.45, -0.03, 0.48), axis=(1, 0, 0), colour="#8FF0D0"))

# --- Taffycat (Epic, Candy): pink caracal; mint taffy tufts on the ear tips are separate parts that stretch (animated in game)
TAFFY = "Epic animated part. Each tuft stretches: scale Y 1 to 1.7 over 0.6 s with its base edge fixed (pivot at the bottom), hold 0.2 s, snap back with Bounce easing over 0.15 s. Repeat about every 4 s, left and right tufts alternating (offset 2 s)."
CREATURES["Taffycat"] = dict(src="Caracal", biome="Sunbaked Dunes", game_scale=1.7, rarity="Epic", island="Candy", contrast=0.9, sky="blue",
    default=["#FF8FC4", "#D9609E", "#FFD0E6"],
    parts={"Head": ["#FFB0D4", "#E57DAE", "#FFF2F8"], "EarL": ["#FF7DB8", "#CF5594", "#FFB0D6"], "EarR": ["#FF7DB8", "#CF5594", "#FFB0D6"],
           **{k: ["#E5559A", "#B03A78", "#FF8EBF"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}, "Tail": ["#FF7DB8", "#CF5594", "#FFB0D6"]},
    accent=["#FFE6F1", "#F0A0C8", "#FFF4F9"],
    addons=[dict(name="EarTuftL", kind="free", parent="EarL", centres=[(5, -4, 33)], size=(1.5, 1.5, 6), colour="#8FF0D0", material="Neon", motion=TAFFY),
            dict(name="EarTuftR", kind="free", parent="EarR", centres=[(-5, -4, 33)], size=(1.5, 1.5, 6), colour="#8FF0D0", material="Neon", motion=TAFFY)],
    dab=dict(group="Body", target=(0.5, -0.1, 0.9), axis=(1, 0, 0), colour="#FFF1A8"))
