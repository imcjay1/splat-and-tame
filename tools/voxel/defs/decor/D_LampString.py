"""Lamp string: a catenary of small lanterns between two stout posts, 16 studs wide (X), anchor = centre. A glowing
bulbs (glow) in warm sequence, B paper lanterns (cloth/flower_a) with glow cores, C round fairy bulbs alternating with
tiny flags. glow voxels become the Neon part."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_LampString", "category": "prop", "tags": ["decor", "lamps", "glow", "string"], "island": "any",
        "islands": ISL, "size": (32, 18, 4), "variants": {"A": {}, "B": {}, "C": {}}}


def sy(x, W):
    t = (x - 2) / (W - 5)
    return 15 - int(round(3 * 4 * t * (1 - t)))


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    for x in (0, W - 2):
        post(g, x, 1, 0, 16, 2, "bark")
        g.box(x, 16, 1, x + 2, 17, 3, "bark.light")
        g.set(x, 17, 1, "metal"); g.set(x + 1, 17, 2, "metal")
    for x in range(2, W - 2):
        g.set(x, sy(x, W), 1, "bark.shade")
    for i, x in enumerate(range(5, W - 5, 4)):
        y = sy(x + 1, W)
        g.set(x + 1, y - 1, 1, "metal")
        if v == "A":
            g.box(x, y - 4, 1, x + 2, y - 1, 3, "glow")
            g.set(x, y - 4, 1, "glow.shade") if False else None
        elif v == "B":
            col = ["flower_a", "cloth", "roof", "cloth2"][i % 4]
            g.box(x - 1, y - 5, 1, x + 3, y - 2, 3, col)
            g.box(x, y - 6, 1, x + 2, y - 5, 3, col + ".shade")
            g.box(x, y - 4, 1, x + 2, y - 3, 3, "glow")
            g.box(x, y - 2, 1, x + 2, y - 1, 3, col + ".light")
        else:
            if i % 2 == 0:
                g.box(x, y - 4, 1, x + 2, y - 1, 3, "glow")
                g.box(x - 1, y - 3, 1, x + 3, y - 2, 3, "glow")
            else:
                col = ["flower_a", "cloth"][(i // 2) % 2]
                g.box(x, y - 4, 1, x + 3, y - 1, 2, col)
                g.box(x + 1, y - 5, 1, x + 2, y - 4, 2, col)
