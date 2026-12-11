"""Static pool: a shallow glowing teal pool in a slate rim, sparking with little bolts, the heart of the Static Marsh.
About 12 x 12 studs, 1 stud deep. Variants A round, B oval, C with a rod. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_StaticPool", "category": "prop", "tags": ["storm", "decor", "water"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 12, 24), "budget": 1200,
    "variants": {"A": {"k": "round"}, "B": {"k": "oval"}, "C": {"k": "rod"}},
}


def build(g, ctx):
    k = ctx.params["k"]
    rx, rz = (11, 11) if k != "oval" else (11.5, 7.5)
    g.chamfer_box(int(12 - rx), 0, int(12 - rz), int(12 + rx), 3, int(12 + rz), "rock", corner=4)
    g.chamfer_box(int(12 - rx) + 2, 2, int(12 - rz) + 2, int(12 + rx) - 2, 3, int(12 + rz) - 2, "water", corner=4)
    g.chamfer_box(int(12 - rx) + 3, 2, int(12 - rz) + 3, int(12 + rx) - 3, 3, int(12 + rz) - 3, "glow", corner=4)
    g.speckle(g.is_("glow"), "leaf_alt" if False else "glow.light", 0.2, seed=5)
    g.speckle(g.is_("rock") & (g.Y >= 2), "moss" if False else "grass", 0.3, seed=2)
    bolt(g, 8, 10, 12, 6, seed=1); bolt(g, 16, 9, 10, 5, seed=2)
    if k == "rod":
        pole(g, 11, 11, 3, 12, w=2); g.box(11, 12, 11, 13, 13, 13, "accent")
