"""Snapped airship propeller: a four-blade metal and yellow propeller on a bent shaft stuck in a slate stump.
About 10 x 12 x 4 studs. Variants A upright, B fallen, C twin props. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_AirshipProp", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 28, 10), "budget": 1200,
    "variants": {"A": {"kind": "up"}, "B": {"kind": "fallen"}, "C": {"kind": "twin"}},
}


def prop(g, cx, cy, z, r):
    g.box(cx - 2, cy - 2, z - 1, cx + 2, cy + 2, z + 3, "gold")
    for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for t in range(2, r):
            x, y = cx + dx * t, cy + dy * t
            wd = 2 if t < r - 3 else 3
            g.box(x - (wd // 2 if dy else 0), y - (wd // 2 if dx else 0), z, x - (wd // 2 if dy else 0) + (wd if dy else 1), y - (wd // 2 if dx else 0) + (wd if dx else 1), z + 2, "metal.light" if t < r - 3 else "accent")


def build(g, ctx):
    k = ctx.params["kind"]
    plinth(g, 12, 5, 8, 4, 4, "rock", seed=1, th=2)
    if k == "up":
        g.box(11, 4, 4, 13, 14, 6, "metal"); prop(g, 12, 16, 4, 10)
    elif k == "fallen":
        g.box(4, 4, 4, 20, 6, 6, "metal"); prop(g, 20, 5, 4, 5) if False else None
        g.box(18, 4, 3, 24, 12, 4, "metal.light"); g.box(14, 6, 2, 22, 7, 3, "accent")
        g.box(6, 6, 3, 12, 14, 4, "metal.light"); g.box(8, 14, 3, 10, 18, 4, "accent")
    else:
        g.box(6, 4, 4, 8, 12, 6, "metal"); prop(g, 7, 14, 4, 7)
        g.box(17, 4, 4, 19, 8, 6, "metal"); prop(g, 18, 10, 4, 6)
    slate_skin(g, drip=0)
