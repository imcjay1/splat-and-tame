"""H_Lawn_A and H_LawnTerrace_A: the hub lawn (pass 5b, world/hub5b) on the shared area atlas, so no tile seams.

The hub used 72 T_Ground_Flat_32_D tiles: a unique texture whose top region sits beside the soil column and the
unused black of its 1024 x 512 page with no gutter, so every rotated tile edge sampled soil or black (a dark grid
across the lawn, worse with mips at distance). These pieces paint grass with atlas roles instead (the atlas swatches
tile), in 96-stud panels.

- H_Lawn_A: 96 x 4 x 96, top 4 above the pivot (place at y = -4: top at the lawn, y 0).
- H_LawnTerrace_A: 128 x 7 x 128, the inner lawn ring round the plaza: three 1-stud grass steps (half sizes 64, 62,
  60, corners notched 8) up to a terrace 3 over the lawn; place at y = -4 (top at +3). The plaza dais stands on it.
Grass tops with broad light and shade patches (4-stud cells, blobs about 20 across), soil sides. T tier, 1 stud. Anchor = bottom
centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403
from voxkit import noise  # noqa: E402

META = {
    "name": "H_Lawn",
    "category": "terrain",
    "tags": ["hub", "walkable", "terrain", "tileable"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 1.0,
    "size": (96, 4, 96),
    "ground_y": 4,
    "budget": 3200,
    "variants": {"A": {}},
}


def paint_lawn(g, seed):
    """(hub6) irregular patches, no grid: the 4-stud-cell blobs of 5b read as pale squares tiling the lawn. Now two
    smooth noise fields at different scales and thresholds (organic edges, 1-stud steps), plus shapes.ground_decals
    spots and flower clusters, so no two panels match and nothing lines up with the panel grid."""
    from voxkit import shapes
    top = g.exposed_top()
    g.fill(g.solid & ~top, "soil")
    g.fill(top, "grass")
    W, _, D = g.shape
    big = noise.value2d(W, D, 26.0, seed, octaves=2)[:, None, :]
    small = noise.value2d(W, D, 9.0, seed + 5, octaves=2)[:, None, :]
    g.fill(top & (big > 0.64) & (small > 0.42), "grass.light")
    g.fill(top & (big < 0.3) & (small < 0.6), "grass.shade")
    shapes.ground_decals(g, top, "grass.dark", seed=seed + 9, cluster_roles=("flower_a", "flower_b"))


def build(g, ctx):
    g.box(0, 0, 0, g.W, g.H, g.D, "soil")
    paint_lawn(g, ctx.seed + 7)
