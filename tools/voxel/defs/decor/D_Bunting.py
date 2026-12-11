"""Bunting: a string of flags between two stout poles (A pennant triangles in four colours, B round flags with
a ribbon bow, C pennants with small lanterns between them). 16 studs wide (X), 8 tall. Anchor = centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Bunting", "category": "prop", "tags": ["decor", "bunting", "flag"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (32, 18, 4),
        "variants": {"A": {}, "B": {}, "C": {}}}

COLS = ["flower_a", "cloth", "roof", "flower_b"]


def string_y(x, W):
    t = (x - 2) / (W - 5)
    return 15 - int(round(3 * 4 * t * (1 - t)))


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    z = 1
    for x in (0, W - 2):
        post(g, x, 1, 0, 16, 2, "bark")
        g.box(x, 16, 1, x + 2, 17, 3, "bark.light")
        g.box(x - 1 if x == 0 else x, 0, 0, x + 3 if x == 0 else x + 3, 1, 4, None) if False else None
    for x in range(2, W - 2):
        g.set(x, string_y(x, W), z, "bark.shade")
    for i, x in enumerate(range(5, W - 5, 6)):
        y = string_y(x + 2, W)
        col = COLS[i % 4]
        if v in "AC":
            for r in range(5):  # inverted triangle 5 wide, 5 tall
                g.box(x + r // 2, y - 1 - r, z, x + 5 - r // 2, y - r, z + 1, col)
            g.paint(g.is_(col) & (g.Y == y - 1), col + ".light")
            g.paint(g.is_(col) & (g.Y == y - 5), col + ".shade")
        else:
            g.box(x, y - 4, z, x + 4, y - 1, z + 1, col)
            g.box(x + 1, y - 5, z, x + 3, y - 4, z + 1, col)
            g.box(x + 1, y - 1, z, x + 3, y, z + 1, col)
            g.set(x + 1, y - 3, z, col + ".light"); g.set(x + 2, y - 3, z, col + ".light")
            g.set(x + 1, y - 2, z, "trim"); g.set(x + 2, y - 2, z, "trim")
            g.set(x, y, z, "trim"); g.set(x + 3, y, z, "trim")
    if v == "C":
        for x in (8, 14, 20, 26)[:3]:
            y = string_y(x + 2, W)
            g.box(x + 2, y - 4, z, x + 3, y - 1, z + 1, "glow") if False else None
    if v == "C":
        for x in (10, 16, 22):
            y = string_y(x, W)
            g.set(x, y - 1, z, "metal")
            g.box(x - 1, y - 2, z, x + 1, y - 1, z + 1, "metal") if False else None
            g.box(x - 1, y - 5, z, x + 1, y - 2, z + 1, "glow")
            g.box(x - 1, y - 6, z, x + 1, y - 5, z + 1, "metal")
