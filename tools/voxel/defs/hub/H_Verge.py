"""H_Verge_16_A (pass 9b): a flower verge along a path, 16 x 1.5 studs, a low grass strip a half stud high with clumps of
flowers in the hub's pink, cream, Kaizen blue and gold. Walk-through (no collision). Anchor = bottom centre, long axis X."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Verge_16",
    "category": "prop",
    "tags": ["hub", "decor", "flowers"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (32, 3, 3),
    "budget": 140,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    # one low leafy strip with the blossoms painted on its top (paint, not geometry: 64 verges must stay cheap)
    g.box(0, 0, 0, W, 2, D, "leaf")
    g.paint(region(g, 0, 0, 0, W, 1, D), "grass")
    cols = ("flower_a", "flower_b", "accent2", "cloth2")
    for i, x in enumerate(range(1, W - 1, 3)):
        g.set(x, 1, 1 + (i % 2), cols[i % 4])
