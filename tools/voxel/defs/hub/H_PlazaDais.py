"""H_PlazaDais_A: the raised hub plaza (pass 5, world/hub5), 96 x 96 studs, top 3 studs over the lawn. Three 1-stud
steps round the whole edge (2 studs deep each, so every path walks up from any side; the walk-steps check only flags
0.1 to 0.6 stud steps), each step with its corners cut back in an 8-stud notch so the outline steps in at the corners
and the collision boxes (two per level, hub.py) match the art exactly. The top is paved in broad concentric bands of
pale stone and warm path stone with a gold inlay ring round the fountain (the Golden Flock ring) and gold-capped
corner bastions. One mesh for the 36 plaza tiles it replaces. T tier (1 stud). The pivot is 2 under the lawn: place at
y = -2 (top at +3). Anchor = bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_PlazaDais",
    "category": "terrain",
    "tags": ["hub", "walkable", "terrain"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 1.0,
    "size": (96, 5, 96),
    "ground_y": 5,
    "budget": 2600,
    "variants": {"A": {}},
}

LEVELS = ((48, 3), (46, 4), (44, 5))     # (half size, top row) per level: step 1 at the lawn +1, the top at +3
NOTCH = 8


def build(g, ctx):
    c = 48.0
    ax, az = np.abs(g.X + 0.5 - c), np.abs(g.Z + 0.5 - c)
    for h, top in LEVELS:
        inside = (ax < h) & (az < h) & ~((ax >= h - NOTCH) & (az >= h - NOTCH))
        g.fill(inside & (g.Y < top), "stone")
    # risers a shade darker, treads pale; the top paved in concentric bands
    r = np.maximum(ax, az)
    top_rows = g.exposed_top()
    g.fill(g.solid & ~top_rows, "stone.shade")
    g.fill(top_rows & (g.Y < 4), "stone")
    band = np.floor(r / 8).astype(int)
    paving = top_rows & (g.Y == 4)
    g.fill(paving & (band % 2 == 0), "path")
    g.fill(paving & (band % 2 == 1), "stone")
    # gold ring round the fountain (centre at plaza (0, 6): grid (48, 54)), radius 22 to 23
    rr = np.hypot(g.X + 0.5 - 48, g.Z + 0.5 - 54)
    g.fill(paving & (rr >= 22) & (rr < 23.5), "gold")
    # gold caps on the four corner bastions of the top level
    g.fill(paving & (ax >= 44 - NOTCH - 3) & (az >= 44 - NOTCH - 3) & (ax < 44 - NOTCH + 1) & (az < 44 - NOTCH + 1),
           "gold.light")
