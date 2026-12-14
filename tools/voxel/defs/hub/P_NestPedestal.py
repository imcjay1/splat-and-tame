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
    "budget": 260,
    "variants": {"A": {}},
    "sockets": {"nestTop": {"centreStuds": [0, 2.5, 0], "note": "where the pod sits (inside the bowl)"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    dx, dz = g.X + 0.5 - W / 2.0, g.Z + 0.5 - D / 2.0
    r = np.sqrt(dx ** 2 + dz ** 2)
    g.fill((r < 3.6) & (g.Y < 1), "stone")
    g.fill((r < 2.6) & (g.Y >= 1) & (g.Y < 4), "stone")
    g.paint((r < 2.6) & (g.Y == 3), "cloth2")
    # nest bowl: a ring of twigs two voxels high with a lining in the middle
    ring = (r < 4.0) & (r >= 2.6) & (g.Y >= 4) & (g.Y < 6)
    g.fill(ring, "bark")
    weave = H(g, g.X, g.Y, g.Z, 5) > 0.55
    g.paint(ring & weave, "wood")
    g.fill((r < 2.6) & (g.Y == 4), "trim")
