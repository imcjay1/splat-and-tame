"""H_GardenBed_A: a raised garden bed for the hub lawn (pass 6, world/hub6), 16 x 3 x 48 studs: a 1-stud stone kerb
step round a bed whose grass top is 3 over the lawn, with soil showing under the turf edge and flower clumps. The
gardens between the plots (hedges, planter, tree) stand on it: a height change beyond the plaza. Place at y = 0.
Collision: two boxes in hub.py (kerb +1 ring left walkable round a +3 top). Anchor = bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
from voxkit import noise  # noqa: E402

META = {
    "name": "H_GardenBed",
    "category": "terrain",
    "tags": ["hub", "walkable", "terrain"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 1.0,
    "size": (16, 3, 48),
    "ground_y": 3,
    "budget": 900,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    g.chamfer_box(0, 0, 0, W, 1, D, "stone", corner=2)
    g.chamfer_box(1, 1, 1, W - 1, 3, D - 1, "soil", corner=2)
    top = g.exposed_top() & (g.Y == 2)
    g.fill(top, "grass")
    n = noise.value2d(W, D, 5.0, ctx.seed + 3, octaves=1)[:, None, :]
    g.fill(top & (n > 0.66), "flower_a")
    g.fill(top & (n < 0.24), "flower_b")
    g.fill(g.exposed_top() & (g.Y == 0), "stone.light")
