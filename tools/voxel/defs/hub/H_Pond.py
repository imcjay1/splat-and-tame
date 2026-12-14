"""H_Pond_A: a small round hub pond (pass 9), 12 x 12 studs, rim 1 stud high: a lumpy stone rim with grass tufts,
water a half stud below the rim, lily pads with pink flowers and reeds. Water is a palette role (opaque), no
transparency. Collision: a rim ring is not needed (the player walks round it; hub.py adds one low box). Anchor =
bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
from voxkit import noise  # noqa: E402

META = {
    "name": "H_Pond",
    "category": "prop",
    "tags": ["hub", "decor", "water"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (24, 4, 24),
    "budget": 720,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    dx, dz = g.X + 0.5 - W / 2.0, g.Z + 0.5 - D / 2.0
    r = np.sqrt(dx ** 2 + dz ** 2)
    ang = np.arctan2(dz, dx)
    edge = 11.4 * (1 + 0.06 * np.cos(ang * 5 + 0.7) + 0.03 * np.cos(ang * 9))
    rim = (r < edge) & (r >= edge - 2.0)
    hh = noise.value2d(W, D, 3.0, g.seed + 3, octaves=1)[:, None, :]
    g.fill(rim & (g.Y < 1), "stone")
    g.fill(rim & (g.Y >= 1) & (g.Y < 2) & (hh > 0.25), "stone")
    g.paint(rim & (g.Y == 1) & (hh > 0.75), "stone.light")
    g.fill((r < edge - 2.0) & (g.Y < 1), "water")
    for (x, z) in ((8, 8), (9, 8), (8, 9), (15, 12), (16, 12), (15, 13), (11, 15), (12, 15), (12, 16)):
        g.set(x, 0, z, "leaf")
    for (x, z) in ((8, 9), (15, 13), (11, 16)):
        g.box(x, 1, z, x + 1, 2, z + 1, "flower_a")
    g.paint(rim & g.exposed_top() & (hh < 0.3), "grass")
    for (x, z, h) in ((4, 10, 3), (5, 12, 4), (19, 7, 3), (18, 16, 4)):
        g.box(x, 1, z, x + 1, 1 + h, z + 1, "leaf.dark")
        g.box(x, 1 + h - 1, z, x + 1, 1 + h, z + 1, "bark")
