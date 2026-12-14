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
    "budget": 360,
    "variants": {"A": {"f1": "flower_a", "f2": "flower_b"}, "B": {"f1": "accent2", "f2": "cloth2"}},
}


def build(g, ctx):
    p = ctx.params
    W, Hh, D = g.shape
    dx, dz = g.X + 0.5 - W / 2.0, g.Z + 0.5 - D / 2.0
    r = np.sqrt(dx ** 2 + dz ** 2)
    ang = np.arctan2(dz, dx)
    edge = 7.6 * (1 + 0.05 * np.cos(ang * 6 + 1.0))
    g.fill((r < edge) & (r >= edge - 1.2) & (g.Y < 1), "stone")
    g.fill((r < edge - 1.2) & (g.Y < 1), "soil")
    h = noise.value2d(W, D, 2.0, g.seed + 7, octaves=1)[:, None, :]
    clump = (r < edge - 1.8) & (h > 0.18)
    g.fill(clump & (g.Y >= 1) & (g.Y < 2), "leaf")
    # blooms in two big blobs per colour (blob noise, not speckle: every colour island is its own merge)
    k = noise.value2d(W, D, 3.0, g.seed + 11, octaves=1)[:, None, :]
    top = clump & (g.Y == 1)
    g.paint(top & (k > 0.6), p["f1"])
    g.paint(top & (k < 0.3), p["f2"])
    # tall blooms in the middle
    for (x, z, f) in ((6, 7, "f1"), (9, 8, "f2")):
        g.box(x, 2, z, x + 1, 4, z + 1, p[f])
