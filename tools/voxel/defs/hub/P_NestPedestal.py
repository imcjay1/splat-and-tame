"""P_NestPedestal_A: the plot's Paint Nest pedestal (pass 9, R9), 4 x 4 studs, 3 studs tall: a round stone pedestal
with a gold band and a twig nest bowl on top (bark and wood weave, cream lining), where the nested pod sits. No Neon.
hub.json puts one beside each plot's spawn pad (10 studs) with a marker part on its top tagged PaintNest (the client
NestSpot draws the countdown and the prompt there) and PlotNestSpot. Collision: a box in hub.py. Anchor = bottom
centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_NestPedestal",
    "category": "prop",
    "tags": ["plot", "nest"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (8, 6, 8),
    "budget": 160,
    "variants": {"A": {}},
    "sockets": {"nestTop": {"centreStuds": [0, 2.5, 0], "note": "where the pod sits (inside the bowl)"}},
}


def build(g, ctx):
    # (hub9b) chamfered boxes instead of round outlines: about half the triangles
    W, Hh, D = g.shape
    g.chamfer_box(1, 0, 1, W - 1, 4, D - 1, "stone", corner=1)
    g.paint(region(g, 0, 3, 0, W, 4, D), "cloth2")
    g.chamfer_box(0, 4, 0, W, 6, D, "bark", corner=1)          # the twig bowl
    g.box(2, 5, 2, W - 2, 6, D - 2, None)
    g.paint(region(g, 0, 5, 0, W, 6, D) & (H(g, g.X, g.Y, g.Z, 5) > 0.6), "wood")
    g.fill(region(g, 2, 4, 2, W - 2, 5, D - 2) & ~g.solid, "trim")
