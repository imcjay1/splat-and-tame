"""Airship dock: a plank deck on piles with metal edging, bollards, a lamp and a mooring mast with a yellow pennant.
Walkable deck at 4 studs. About 24 x 15 x 16 studs. Variants A bare deck, B with crates and barrels, C with the mast and
a gangway. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Dock", "category": "building", "tags": ["building", "walkable", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (48, 34, 32), "ground_y": 8, "budget": 3500,
    "variants": {"A": {"extra": "none"}, "B": {"extra": "cargo"}, "C": {"extra": "mast"}},
}


def build(g, ctx):
    k = ctx.params["extra"]
    for x in (3, 22, 43):
        for z in (3, 27):
            g.box(x, 0, z, x + 3, 6, z + 3, "bark")
            g.box(x - 1, 0, z - 1, x + 4, 1, z + 4, "rock")
    g.box(0, 6, 0, 48, 8, 32, "wood")
    g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade", "wood"), width=2, axis="x")
    g.box(0, 5, 0, 48, 6, 32, "metal"); g.box(0, 7, 0, 48, 8, 1, "metal.light"); g.box(0, 7, 31, 48, 8, 32, "metal.light")
    for x in range(2, 48, 12):
        g.box(x, 8, 1, x + 2, 12, 3, "bark"); g.box(x, 12, 1, x + 2, 13, 3, "metal")
    g.box(2, 12, 1, 46, 13, 3, None) if False else None
    for x in (4, 44):
        g.box(x, 8, 15, x + 3, 12, 18, "metal"); g.box(x - 1, 12, 14, x + 4, 13, 19, "metal.light")
    g.box(24, 8, 28, 26, 22, 30, "bark"); g.box(23, 22, 27, 27, 24, 31, "metal"); g.box(24, 24, 28, 26, 26, 30, "glow")
    if k == "cargo":
        for (x, z, s) in ((8, 6, 6), (14, 8, 5), (10, 13, 4), (36, 20, 6), (31, 24, 4)):
            g.box(x, 8, z, x + s, 8 + s, z + s, "wood")
            g.planks(g.is_("wood") & (g.Y >= 8), ("wood.light", "wood", "wood.shade"), width=1, axis="y", seed=4)
            g.box(x, 8 + s - 1, z, x + s, 8 + s, z + s, "metal")
        for (x, z) in ((18, 10), (21, 6)):
            g.chamfer_box(x, 8, z, x + 4, 14, z + 4, "bark", corner=1); g.box(x, 10, z, x + 4, 11, z + 4, "metal")
    if k == "mast":
        g.box(5, 8, 24, 8, 36, 27, "metal"); g.box(4, 8, 23, 9, 10, 28, "metal.light")
        g.box(4, 36, 23, 9, 38, 28, "gold"); g.box(6, 38, 25, 7, 40, 26, "glow")
        g.box(8, 30, 25, 18, 34, 26, "accent"); g.box(12, 31, 25, 18, 33, 26, "accent.light")
        g.box(18, 8, 14, 30, 9, 20, "wood")
        for i in range(10):
            g.box(30 + i, 8 - (i // 3), 14, 31 + i, 9 - (i // 3), 20, "wood")
    g.speckle(g.exposed_top() & g.is_any("wood", "wood.light"), "grass", 0.05, seed=1)
