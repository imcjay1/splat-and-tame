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
CREATURES["Emberbrush"] = dict(src="Fox", biome="Sunny Meadow", game_scale=2.0, rarity="Rare", island="Meadow", contrast=0.7, sky="blue",
    default=["#FF9F6B", "#E0764A", "#FFE0C0"],
    parts={k: ["#E0764A", "#B85530", "#FF9F6B"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")},
    accent=["#FFD9A0", "#E6A93E", "#FFE9A0"],
    addons=[dict(name="TailTipGlow", kind="tip", parent="Tail2", axis=2, depth=3, shell=False, colour="#FFD166", material="Neon", note="glowing trim, Rare"),
            dict(name="EarTipGlowL", kind="tip", parent="EarL", axis=2, depth=2, shell=False, colour="#FFD166", material="Neon", note="glowing trim, Rare"),
            dict(name="EarTipGlowR", kind="tip", parent="EarR", axis=2, depth=2, shell=False, colour="#FFD166", material="Neon", note="glowing trim, Rare")],
    dab=dict(group="Body", target=(0.9, 0.07, 0.56), axis=(1, 0, 0), colour="#7BC96F"))

MOTE = "Epic animated part. Drifts up 1.5 studs over 2.5 s while shrinking to 0 scale and fading to full transparency, then resets to rest. Four motes (AntlerMote1 to 4) staggered by 0.6 s, loop forever."
CREATURES["Glimmerhorn"] = dict(src="Stag", biome="Sunny Meadow", game_scale=1.6, rarity="Epic", island="Meadow", contrast=0.7, sky="blue",
    default=["#EDB95C", "#C88A34", "#FFE08C"],
    parts={"Antlers": ["#C99A4A", "#8E5E24", "#E9C27A"], "EarL": ["#F4A261", "#CC7A3E", "#FFC48A"], "EarR": ["#F4A261", "#CC7A3E", "#FFC48A"],
           **{k: ["#C88A34", "#9A6420", "#EDB95C"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}},
    accent=["#FFF1C0", "#E6A93E", "#FFF6D0"],
    addons=[dict(name="AntlerMote1", kind="free", parent="Head", centres=[(-12, -4, 36)], size=(2, 2, 2), colour="#FFD166", material="Neon", motion=MOTE),
            dict(name="AntlerMote2", kind="free", parent="Head", centres=[(12, -4, 37)], size=(2, 2, 2), colour="#7BC96F", material="Neon", motion=MOTE),
            dict(name="AntlerMote3", kind="free", parent="Head", centres=[(-9, -4, 39)], size=(2, 2, 2), colour="#FF9F6B", material="Neon", motion=MOTE),
            dict(name="AntlerMote4", kind="free", parent="Head", centres=[(9, -4, 40)], size=(2, 2, 2), colour="#FFD166", material="Neon", motion=MOTE)],
    dab=dict(group="Body", target=(0.4, 0.1, 0.9), axis=(1, 0, 0), colour="#7BC96F"))

# --- Gumdrop (Uncommon, Candy): mint body with pink stripes (pattern painted into atlas by 3D height)
CREATURES["Gumdrop"] = dict(src="Capuchin", biome="Misty Jungle", dark_groups=("Body","Head","ArmL","ArmR","LegL","LegR","Tail1","Tail2"), game_scale=1.75, rarity="Uncommon", island="Candy", contrast=0.7, sky="blue",
    default=["#8FF0D0", "#55C9A8", "#CFFFEC"],
    parts={"CoconutBowl": ["#FF9CCB", "#D9689F", "#FFC4E0"],
           **{k: ["#6FDDBA", "#47B392", "#A8F5DC"] for k in ("LegL", "LegR", "Tail1", "Tail2")}},
    accent=["#C8FFEA", "#55C9A8", "#E6FFF5"],
    pattern=dict(groups=["Body", "ArmL", "ArmR", "Tail1", "Tail2"], fn=stripes(2, 4, 2), ramp=["#FF8FC7", "#D9609F", "#FFC0E0"]),
    dab=dict(group="Body", target=(0.55, 0.2, 0.7), axis=(1, 0, 0), colour="#FFF1A8"))

# --- Sugarflick (Rare, Candy): cream-yellow fennec, pink ears, Neon pink trim on both ear tips
CREATURES["Sugarflick"] = dict(src="FennecFox", biome="Sunbaked Dunes", game_scale=1.91, rarity="Rare", island="Candy", contrast=0.7, sky="blue",
    dark_groups=("Body", "Head", "EarL", "EarR", "LegFL", "LegFR", "LegBL", "LegBR", "Tail"),
    default=["#FFEFA8", "#E6C466", "#FFFBD2"],
    parts={"EarL": ["#FFE0EE", "#EDB0CF", "#FFF2F8"], "EarR": ["#FFE0EE", "#EDB0CF", "#FFF2F8"], "Canteen": ["#FFB27A", "#D98448", "#FFD2A8"],
           **{k: ["#F2D77E", "#CDA848", "#FFF0B0"] for k in ("LegFL", "LegFR", "LegBL", "LegBR")}, "Tail": ["#F7E08A", "#D6B050", "#FFF3BC"]},
    accent=["#FFC4E0", "#E88AB8", "#FFE0F0"],
    addons=[dict(name="EarTipGlowL", kind="tip", parent="EarL", axis=2, depth=3, shell=False, colour="#FF8FC7", material="Neon", note="glowing trim, Rare"),
            dict(name="EarTipGlowR", kind="tip", parent="EarR", axis=2, depth=3, shell=False, colour="#FF8FC7", material="Neon", note="glowing trim, Rare")],
    dab=dict(group="Body", target=(0.45, -0.03, 0.48), axis=(1, 0, 0), colour="#8FF0D0"))

# --- Taffycat (Epic, Candy): pink caracal; mint taffy tufts on the ear tips are separate parts that stretch (animated in game)
TAFFY = "Epic animated part. Each tuft stretches: scale Y 1 to 1.7 over 0.6 s with its base edge fixed (pivot at the bottom), hold 0.2 s, snap back with Bounce easing over 0.15 s. Repeat about every 4 s, left and right tufts alternating (offset 2 s)."
CREATURES["Taffycat"] = dict(src="Caracal", biome="Sunbaked Dunes", game_scale=1.7, rarity="Epic", island="Candy", contrast=0.7, sky="blue",
    dark_groups=("Body", "Head", "EarL", "EarR", "LegFL", "LegFR", "LegBL", "LegBR", "Tail"),
    default=["#FF9CCB", "#D9689F", "#FFC4E0"],
    parts={"EarL": ["#FF82BC", "#C95A92", "#FFB0D6"], "EarR": ["#FF82BC", "#C95A92", "#FFB0D6"],
           **{k: ["#F985B8", "#C95A92", "#FFB0D6"] for k in ("LegFL", "LegFR", "LegBL", "LegBR", "Tail")}},
    accent=["#FFD6EA", "#E88AB8", "#FFEAF4"],
    addons=[dict(name="EarTuftL", kind="free", parent="EarL", centres=[(5, -4, 33)], size=(1.5, 1.5, 6), colour="#8FF0D0", material="SmoothPlastic", motion=TAFFY),
            dict(name="EarTuftR", kind="free", parent="EarR", centres=[(-5, -4, 33)], size=(1.5, 1.5, 6), colour="#8FF0D0", material="SmoothPlastic", motion=TAFFY)],
    dab=dict(group="Body", target=(0.5, -0.1, 0.9), axis=(1, 0, 0), colour="#FFF1A8"))
