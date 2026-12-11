"""Picnic tables with bench seats: A plain, B with a check cloth, jug and apples, C with a striped parasol through
the middle. 9 x 7 studs; the parasol variant is 13 studs tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PicnicTable", "category": "prop", "tags": ["decor", "table", "seat", "solid"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (28, 28, 20),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    # A-frame legs
    for x in (4, W - 6):
        wood_box(g, x, 0, 3, x + 2, 11, 5, "bark", axis="y", width=1)
        wood_box(g, x, 0, 15, x + 2, 11, 17, "bark", axis="y", width=1)
    # table top
    wood_box(g, 2, 11, 4, W - 2, 13, 16, "wood", axis="y", width=2, seed=1)
    # benches (front and back)
    wood_box(g, 4, 6, 0, W - 4, 8, 4, "wood", axis="x", width=2, seed=4)
    wood_box(g, 4, 6, 16, W - 4, 8, 20, "wood", axis="x", width=2, seed=5)
    for x in (6, W - 8):
        g.box(x, 0, 1, x + 2, 6, 3, "bark")
        g.box(x, 0, 17, x + 2, 6, 19, "bark")
    if v == "B":
        g.box(4, 13, 5, W - 4, 14, 15, "flower_a")
        checker(g, g.is_("flower_a") & (g.Y == 13), "flower_a", "trim", 2)
        g.box(8, 14, 8, 11, 19, 11, "metal.light")
        for x, z in ((17, 9), (19, 12), (16, 12)):
            ball(g, x + 1, 15, z + 1, 1.6, "roof")
            g.set(x + 1, 17, z + 1, "leaf")
    elif v == "C":
        g.box(cx - 1, 13, 9, cx + 1, 25, 11, "bark.light")
        for i in range(5):
            r = 10 - i * 2
        for i in range(5):
            r = 11 - i * 2
            if r < 1:
                break
            g.chamfer_box(cx - r, 19 + i, 10 - r, cx + r, 20 + i, 10 + r, "flower_a", corner=2 if r > 4 else 1)
        stripes(g, g.is_any("flower_a") & (g.Y >= 19), ["flower_a", "trim"], 3, "x")
        g.box(cx - 1, 24, 9, cx + 1, 26, 11, "gold")
