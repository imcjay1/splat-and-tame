"""Rain barrel: a hooped wooden barrel catching rain, glass-blue water on top, a tap and a small tin funnel. About 5 x 5 x
6 studs. Variants A full, B with a lid and bolt-yellow band, C two barrels. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_RainBarrel", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (20, 14, 20), "budget": 1200,
    "variants": {"A": {"k": "full"}, "B": {"k": "lid"}, "C": {"k": "two"}},
}


def barrel(g, cx, cz, h, k):
    g.chamfer_box(cx - 5, 0, cz - 5, cx + 5, h, cz + 5, "wood", corner=2)
    g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=1, axis="y", seed=cx)
    for y in (2, h - 3):
        g.box(cx - 5, y, cz - 4, cx + 5, y + 1, cz + 4, "metal"); g.box(cx - 4, y, cz - 5, cx + 4, y + 1, cz + 5, "metal")
    if k == "lid":
        g.box(cx - 4, h, cz - 4, cx + 4, h + 1, cz + 4, "wood.light"); g.box(cx - 4, h - 2, cz - 5, cx + 4, h - 1, cz + 5, "accent")
    else:
        g.box(cx - 4, h - 1, cz - 4, cx + 4, h, cz + 4, "water")
    g.box(cx - 1, 3, cz - 6, cx + 1, 5, cz - 5, "metal.light")


def build(g, ctx):
    k = ctx.params["k"]
    if k == "two":
        barrel(g, 6, 8, 12, "full"); barrel(g, 14, 12, 10, "lid")
    else:
        barrel(g, 10, 10, 12, k)
