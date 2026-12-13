"""H_LawnTerrace_A: the inner lawn ring round the hub plaza (pass 5b): see H_Lawn.py."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from H_Lawn import paint_lawn  # noqa: E402

META = {
    "name": "H_LawnTerrace",
    "category": "terrain",
    "tags": ["hub", "walkable", "terrain"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 1.0,
    "size": (128, 7, 128),
    "ground_y": 7,
    "budget": 2000,
    "variants": {"A": {}},
}

LEVELS = ((64, 5), (62, 6), (60, 7))     # (half size, top row): the lawn is row 4 (+0), these step to +1, +2, +3
NOTCH = 8


def build(g, ctx):
    c = 64.0
    ax, az = np.abs(g.X + 0.5 - c), np.abs(g.Z + 0.5 - c)
    for h, top in LEVELS:      # from row 3 up: the lawn panels (top at row 4) run under its edge
        inside = (ax < h) & (az < h) & ~((ax >= h - NOTCH) & (az >= h - NOTCH))
        g.fill(inside & (g.Y >= 3) & (g.Y < top), "soil")
    paint_lawn(g, ctx.seed + 11)
