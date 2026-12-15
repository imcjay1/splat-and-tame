"""H_PlotTerrace (pass 9b, world/hub9b): the low terrace each plot stands on, 72 x 72 studs, top 3 over the lawn: three
1-stud grass steps (half sizes 36, 34, 32; corners rounded 2) like the plaza's lawn terrace, on its own texture (no
seams), the top mown in 4-stud stripes along Z with a 1-stud pale stone kerb round the top edge, so a plot reads as a
kept garden room. A: steps on all four sides (corner plots). B: no steps on the -Z side, where the top runs to the edge
(-36) to meet the lawn terrace's top at the plaza ring (middle plots; place with -Z toward the plaza). Place at
y = -4 (top at +3), like H_Lawn. Collision: nested step boxes in hub.py. Anchor = bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
from voxkit import noise  # noqa: E402

META = {
    "name": "H_PlotTerrace",
    "category": "terrain",
    "tags": ["hub", "walkable", "terrain"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 1.0,
    "size": (72, 7, 72),
    "ground_y": 7,
    "budget": 900,
    "variants": {"A": {"flush": False}, "B": {"flush": True}},
}

LEVELS = ((36, 5), (34, 6), (32, 7))   # (half size, top row): rows 0-3 sit under the lawn (top row 4 = +0)


def build(g, ctx):
    c = 36.0
    dx = np.abs(g.X + 0.5 - c)
    dz = g.Z + 0.5 - c
    flush = ctx.params["flush"]
    for h, top in LEVELS:
        az = np.where(dz < 0, np.where(flush, 0.0, -dz), dz) if flush else np.abs(dz)
        corner = (dx >= h - 2) & (az >= h - 2) & ((dx - (h - 2)) + (az - (h - 2)) > 2)
        inside = (dx < h) & (az < h) & ~corner
        g.fill(inside & (g.Y >= 3) & (g.Y < top), "soil")
    top = g.exposed_top()
    g.fill(g.solid & ~top, "soil")
    g.fill(top, "grass")
    # mown stripes on the top level: 4 studs wide, along Z
    up = top & (g.Y == 6)
    g.fill(up & ((g.X // 4) % 2 == 0), "grass.light")
    # pale stone kerb: the outer stud ring of the top level (not on the flush side)
    az_t = np.where(dz < 0, 0.0, dz) if flush else np.abs(dz)
    kerb = up & ((dx >= 31) | (az_t >= 31))
    g.fill(kerb, "stone.light")
    # the steps: a little shade and a few flowers so the banks read as banks
    steps = top & (g.Y < 6)
    n = noise.value2d(72, 72, 7.0, ctx.seed + 3, octaves=1)[:, None, :]
    g.fill(steps & (n > 0.7), "grass.shade")
    k = noise.value2d(72, 72, 2.0, ctx.seed + 9, octaves=1)[:, None, :]
    g.fill(steps & (k > 0.9), "flower_a")
    g.fill(steps & (k < 0.06), "flower_b")
