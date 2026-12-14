"""H_FlowerBed: a round hub flower bed (pass 9), 6 x 6 studs, 1.5 studs high: a low stone kerb ring, soil, leafy clumps
and flowers. A: pink and cream, B: Kaizen blue and gold. Walk-through dressing (no collision). Anchor = bottom
centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
from voxkit import noise  # noqa: E402

META = {
    "name": "H_FlowerBed",
    "category": "prop",
    "tags": ["hub", "decor", "flowers"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (16, 4, 16),
    "budget": 160,
    "variants": {"A": {"f1": "flower_a", "f2": "flower_b"}, "B": {"f1": "accent2", "f2": "cloth2"}},
}


def build(g, ctx):
    # (hub9b) a chamfered stone kerb and a two-step planting instead of a noisy round outline: far fewer triangles
    p = ctx.params
    W, Hh, D = g.shape
    g.chamfer_box(0, 0, 0, W, 2, D, "stone", corner=2)
    g.chamfer_box(1, 2, 1, W - 1, 3, D - 1, "leaf", corner=2)
    g.box(4, 3, 4, W - 4, 4, D - 4, "leaf")
    top = g.exposed_top() & g.is_("leaf")
    k = noise.value2d(W, D, 3.0, g.seed + 11, octaves=1)[:, None, :]
    g.paint(top & (k > 0.55), p["f1"])
    g.paint(top & (k < 0.3), p["f2"])
