"""H_Lantern_A: hub lamp post (pass 9), 3 x 10 studs: stone foot, dark timber post, a lantern head with a gold frame,
warm cream panes (cloth2.light, NOT Neon, so the hub's Neon budget is untouched) and a blue Kaizen cap. Collision: a
post box in hub.py. Anchor = foot centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Lantern",
    "category": "prop",
    "tags": ["hub", "decor", "light"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (6, 20, 6),
    "budget": 260,
    "variants": {"A": {}},
}


def build(g, ctx):
    g.box(0, 0, 0, 6, 2, 6, "stone")
    g.paint(region(g, 0, 1, 0, 6, 2, 6), "stone.light")
    g.box(2, 2, 2, 4, 13, 4, "wood.dark")
    g.box(1, 13, 1, 5, 14, 5, "cloth2")                    # frame base
    g.box(1, 14, 1, 5, 17, 5, "cloth2.light")              # warm panes (not the glow role: no Neon)
    for (x, z) in ((1, 1), (4, 1), (1, 4), (4, 4)):
        g.box(x, 14, z, x + 1, 17, z + 1, "cloth2")         # frame corners
    g.box(0, 17, 0, 6, 18, 6, "accent2")                    # blue cap
    g.box(1, 18, 1, 5, 19, 5, "accent2")
    g.box(2, 19, 2, 4, 20, 4, "cloth2")
