"""Tesla coil: a slate and brass base, a stack of copper windings that narrows upward, a metal toroid and a Neon sphere with
sparks arcing to side electrodes. About 8 x 24 studs. Variants A single coil, B twin coils, C coil with corner rods.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_TeslaCoil", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 54, 24), "budget": 2000,
    "variants": {"A": {"kind": "single"}, "B": {"kind": "twin"}, "C": {"kind": "rods"}},
}


def coil(g, cx, cz, h, wd=4):
    g.chamfer_box(cx - 6, 0, cz - 6, cx + 6, 3, cz + 6, "rock", corner=2)
    g.chamfer_box(cx - 5, 3, cz - 5, cx + 5, 5, cz + 5, "metal", corner=1)
    for y in range(5, h):
        t = (y - 5) / max(1, h - 5)
        w_ = max(2, int(round(wd + 1 - 2 * t)))
        g.chamfer_box(cx - w_, y, cz - w_, cx + w_, y + 1, cz + w_, "gold" if y % 3 else "gold.shade", corner=1)
    g.chamfer_box(cx - 6, h, cz - 6, cx + 6, h + 3, cz + 6, "metal.light", corner=3)
    g.box(cx - 3, h, cz - 3, cx + 3, h + 3, cz + 3, None)
    g.box(cx - 2, h, cz - 2, cx + 2, h + 3, cz + 2, "metal.shade")
    g.box(cx - 2, h + 3, cz - 2, cx + 2, h + 7, cz + 2, "glow")


def build(g, ctx):
    k = ctx.params["kind"]
    if k == "twin":
        coil(g, 7, 12, 24, 3)
        coil(g, 17, 12, 34, 3)
        for i in range(3):
            bolt(g, 11 + i, 36, 12, 8, seed=i, jog=1)
    else:
        coil(g, 12, 12, 36)
        bolt(g, 18, 40, 12, 10, seed=1)
        bolt(g, 5, 40, 12, 9, seed=2)
        if k == "rods":
            for (x, z) in ((2, 2), (21, 2), (2, 21), (21, 21)):
                pole(g, x, z, 0, 16, w=2)
                g.box(x, 16, z, x + 2, 17, z + 2, "glow")
        else:
            for x in (3, 20):
                pole(g, x, 12, 0, 20, w=2); g.box(x, 20, 11, x + 2, 21, 13, "glow")
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
