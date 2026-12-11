"""Stepping stones, flat and ground-hugging (2 voxels high): A three round stones in a diagonal line, B five small
stones in a winding curve, C a stone path with moss and clover tufts. 12 x 12 studs. Walkable by decoration only
(no collider needed; they sit on the ground)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_SteppingStones", "category": "prop", "tags": ["decor", "path"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (24, 4, 24),
        "variants": {"A": {}, "B": {}, "C": {}}}


def stone(g, cx, cz, r, h=2, rz=None, role="stone"):
    rz = rz or r
    d2 = ((g.X + .5 - cx) / r) ** 2 + ((g.Z + .5 - cz) / rz) ** 2
    m = (d2 <= 1.0) & (g.Y < h)
    g.fill(m, role)
    g.fill(m & (g.Y == h - 1) & (d2 > 0.55), role + ".light") if False else None
    g.paint(m & (g.Y == h - 1), role + ".light")
    g.paint(m & (g.Y == 0) , role + ".shade")
    g.paint(m & (d2 > 0.8) & (g.Y == 0), role + ".shade")
    # a lower outer ring step so the edge reads as a chunky disc, not a puck
    ring = (d2 <= 1.0) & (d2 > 0.62) & (g.Y == h - 1)
    g.fill(ring, None)


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        stone(g, 5, 6, 4.5, 2, 4)
        stone(g, 12, 12, 5, 3 - 1, 4.5)
        stone(g, 19, 18, 4.2, 2, 4)
        g.speckle(g.is_any("stone", "stone.light"), "leaf", 0.06, seed=3)
        tuft(g, 8, 0, 9, 2); tuft(g, 16, 0, 15, 2, "leaf.light")
    elif v == "B":
        for x, z, r in ((3, 4, 3), (9, 6, 3.3), (13, 12, 3), (8, 17, 3.2), (16, 20, 3.5)):
            stone(g, x + 1.5, z + 1.5, r, 2)
        g.speckle(g.is_any("stone", "stone.light"), "leaf.light", 0.06, seed=4)
        for x, z in ((6, 11), (12, 5), (11, 18)):
            tuft(g, x, 0, z, 2)
    else:
        for x, z, r in ((4, 5, 3.4), (10, 4, 2.8), (9, 11, 3.6), (16, 11, 3), (15, 18, 3.4), (21, 20, 2.6), (4, 17, 2.8)):
            stone(g, x + 1, z + 1, r, 2)
        for i, (x, z) in enumerate(((3, 11), (13, 7), (12, 14), (19, 15), (8, 20), (20, 6))):
            g.box(x, 0, z, x + 2, 1, z + 2, "grass") if False else None
            tuft(g, x, 0, z, 2 + i % 2, "leaf" if i % 2 else "leaf.light")
        flower(g, 20, 0, 5, 2, "flower_b", "cloth", leaf=False)
        flower(g, 5, 0, 12, 2, "flower_a", "cloth", leaf=False)
        flower(g, 17, 0, 19, 2, "cloth", "trim", leaf=False)
