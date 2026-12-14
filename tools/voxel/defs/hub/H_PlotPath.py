"""H_PlotPath_A (pass 9b): the 16-stud path out of a plot pen's far gate to the terrace edge: an 8-stud flagstone strip
with pale edge stones, half a stud thick, like T_Path_Straight_B but with its ends and sides meshed (the T_Path tiles
leave their ends open to abut the next tile; on a raised plot terrace an open end showed as a see-through slit).
Runs -Z to +Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_PlotPath",
    "category": "path",
    "tags": ["hub", "path", "walkable"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (16, 1, 32),
    "ground_y": 1,
    "closed": ["-y"],
    "budget": 120,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, 1, D, "path")
    g.paint(region(g, 0, 0, 0, 1, 1, D) | region(g, W - 1, 0, 0, W, 1, D), "stone.light")
    # flagstone joints: a light course every 4 studs, offset in the two halves
    for z in range(0, D, 8):
        g.paint(region(g, 1, 0, z, W // 2, 1, z + 1), "path.light")
        g.paint(region(g, W // 2, 0, z + 4, W - 1, 1, z + 5), "path.light")
