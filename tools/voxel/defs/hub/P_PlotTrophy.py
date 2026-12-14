"""P_PlotTrophy_A: the plot's top decoration tier (pass 9, rebirth): a gold paint-pot trophy on a stone plinth, cup
handles, a paint drip of the hub's pink over the rim and a cream star on the plinth front. No Neon. Collision: a plinth
box in hub.py. Anchor = plinth bottom centre; the star faces -Z."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_PlotTrophy",
    "category": "prop",
    "tags": ["plot", "decor"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (10, 18, 10),
    "budget": 450,
    "variants": {"A": {}},
}


def build(g, ctx):
    g.chamfer_box(0, 0, 0, 10, 6, 10, "stone", corner=1)
    g.paint(region(g, 0, 5, 0, 10, 6, 10), "stone.light")
    for (x, y) in ((4, 2), (5, 2), (4, 3), (5, 3), (3, 3), (6, 3), (4, 4), (5, 4)):
        g.set(x, y, 0, "trim")
    g.box(3, 6, 3, 7, 7, 7, "gold.dark")                       # foot
    g.box(4, 7, 4, 6, 9, 6, "gold")                             # stem
    g.cylinder(5, 5, 3.4, 9, 15, "gold")                        # cup
    g.cylinder(5, 5, 2.4, 14, 15, None)
    g.box(3, 14, 3, 7, 15, 7, "accent")                         # pink paint inside
    g.paint(region(g, 0, 13, 0, 10, 15, 10) & g.is_("gold") & (H(g, g.X, 0 * g.X, g.Z, 5) > 0.6), "accent")
    g.paint(region(g, 0, 9, 0, 10, 10, 10) & g.is_("gold"), "gold.light")
    for x in (0, 9):
        g.box(x, 11, 4, x + 1, 14, 6, "gold.dark")              # handles
    g.box(4, 15, 4, 6, 16, 6, "accent")                         # a blob of paint standing proud
