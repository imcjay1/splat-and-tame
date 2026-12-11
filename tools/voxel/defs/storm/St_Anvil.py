"""Giant anvil: a slate plinth under a chunky voxel anvil with a long horn, a tapered waist and a hot yellow face, the
emblem of Anvil Forge. About 14 x 10 x 8 studs. Variants A cold, B glowing hot, C struck by a bolt. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Anvil", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (36, 24, 20), "budget": 1800,
    "variants": {"A": {"hot": False, "bolt": False}, "B": {"hot": True, "bolt": False}, "C": {"hot": False, "bolt": True}},
}


def anvil(g, x0, y0, z0, scale_x=1, hot=False):
    g.chamfer_box(x0 + 3, y0, z0 + 2, x0 + 25, y0 + 2, z0 + 14, "metal.shade", corner=1)
    g.chamfer_box(x0 + 7, y0 + 2, z0 + 4, x0 + 21, y0 + 9, z0 + 12, "metal", corner=2)
    g.chamfer_box(x0 + 2, y0 + 9, z0 + 2, x0 + 26, y0 + 14, z0 + 14, "metal", corner=1)
    for i in range(8):
        g.box(x0 + 26 + i, y0 + 11 + i // 4, z0 + 4 + i // 3, x0 + 27 + i, y0 + 14, z0 + 12 - i // 3, "metal")
    g.box(x0 + 2, y0 + 14, z0 + 3, x0 + 24, y0 + 15, z0 + 13, "metal.light")
    g.paint(g.solid & (g.Y == y0 + 14) & (g.X > x0 + 26), "metal.light")
    if hot:
        g.box(x0 + 5, y0 + 14, z0 + 5, x0 + 21, y0 + 15, z0 + 11, "accent")
        g.box(x0 + 8, y0 + 15, z0 + 7, x0 + 18, y0 + 16, z0 + 9, "glow")
    g.box(x0 + 4, y0 + 9, z0 + 1, x0 + 24, y0 + 10, z0 + 2, "metal.shade")


def build(g, ctx):
    p = ctx.params
    plinth(g, 18, 10, 17.5, 9.5, 4, "rock", seed=1, th=2)
    anvil(g, 3, 4, 0, hot=p["hot"])
    if p["bolt"]:
        bolt(g, 12, 23, 6, 8, seed=3)
        g.box(10, 18, 5, 14, 19, 9, "accent")
    slate_skin(g, drip=1)
