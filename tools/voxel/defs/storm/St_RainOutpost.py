"""Rain-barrel outpost: a small slate lookout hut on stilts with a funnel roof feeding a rain barrel, a ladder and a yellow
flag, the Downpour Docks signature. About 14 x 14 x 20 studs. Variants A and B. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_RainOutpost", "category": "building", "tags": ["building", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (40, 52, 40), "budget": 4500,
    "variants": {"A": {"flag": True}, "B": {"flag": False}},
}


def build(g, ctx):
    for x in (6, 30):
        for z in (6, 30):
            g.box(x, 0, z, x + 4, 14, z + 4, "bark"); g.box(x - 1, 0, z - 1, x + 5, 2, z + 5, "rock")
    g.box(8, 8, 8, 32, 9, 32, "metal")
    g.box(4, 14, 4, 36, 16, 36, "wood"); g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=2, axis="x")
    g.box(6, 16, 6, 34, 32, 34, "stone")
    g.box(8, 16, 8, 32, 32, 32, None)
    g.bricks(g.is_("stone") & (g.Y >= 16), ("stone", "stone.light", "rock", "stone"), length=4, height=2)
    g.box(14, 20, 4, 26, 28, 6, "window"); g.box(13, 19, 3, 27, 20, 6, "trim"); g.box(13, 28, 3, 27, 29, 6, "trim")
    for i in range(10):
        g.chamfer_box(2 + i, 32 + i, 2 + i, 38 - i, 33 + i, 38 - i, "roof" if i % 2 else "roof.light", corner=1) if 38 - i > 2 + i + 2 else None
    g.box(18, 42, 18, 22, 46, 22, "metal"); g.box(17, 46, 17, 23, 47, 23, "water")
    g.chamfer_box(32, 16, 12, 38, 26, 22, "wood", corner=1); g.box(32, 20, 12, 38, 21, 22, "metal"); g.box(33, 25, 13, 37, 26, 21, "water")
    for y in range(0, 16, 2):
        g.box(2, y, 18, 4, y + 1, 22, "wood.light")
    g.box(1, 0, 18, 2, 16, 19, "bark"); g.box(1, 0, 21, 2, 16, 22, "bark")
    if ctx.params["flag"]:
        g.box(19, 47, 19, 21, 60 if False else 50, 21, "metal"); g.box(21, 47, 19, 28, 50, 20, "accent")
    slate_skin(g, drip=1)
