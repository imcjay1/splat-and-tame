"""Sky-fishing jetty end: a short walkable plank pier that ends over the void (front is -Z), posts hanging below the
deck, with a rod, a bucket and a lantern post. ground_y = 18: deck top is walkable, anchor on the island edge. The
back (+Z) edge is flush so it butts against the island lip."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_SkyJetty", "category": "prop", "tags": ["decor", "jetty", "fishing", "walkable"], "island": "any",
        "islands": ISL, "size": (16, 40, 32), "ground_y": 18, "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    for x in (1, W - 3):                                        # hanging posts down below the deck
        for z in (4, 14, 24):
            ln = 18 if z == 24 else (14 if z == 14 else 9)
            g.box(x, 18 - ln, z, x + 2, 16, z + 2, "bark")
    g.box(1, 14, 4, W - 1, 16, 6, "bark.shade") if False else None
    for z0 in range(0, D, 4):                                    # planks across X
        wood_box(g, 0, 16, z0, W, 18, z0 + 4, "wood", axis="x", width=2, seed=z0)
        g.paint(g.is_any("wood", "wood.light", "wood.shade") & (g.Z == z0) & (g.Y == 17), "wood.shade")
    g.box(0, 15, 0, W, 16, D, "bark.shade")                     # stringers
    g.box(1, 13, 2, 3, 16, 30, "bark"); g.box(W - 3, 13, 2, W - 1, 16, 30, "bark")
    for x in (0, W - 2):                                         # end rope posts
        g.box(x, 18, 0, x + 2, 24, 2, "bark"); g.set(x, 24, 0, "bark.light")
    g.box(2, 21, 0, W - 2, 22, 1, "cloth2")
    if v == "A":                                                 # rod + bucket + lantern post
        g.box(W - 5, 18, 4, W - 3, 21, 6, "wood.shade"); g.box(W - 6, 21, 3, W - 2, 22, 7, "metal")
        g.box(W - 5, 22, 4, W - 3, 23, 6, "water")
        g.box(1, 18, 22, 3, 30, 24, "bark"); g.box(0, 30, 21, 4, 34, 25, "glow")
        g.box(0, 34, 21, 4, 35, 25, "metal")
        for k in range(8):
            g.set(3 + k, 18 + k // 2, 5 - k // 3 if False else 6, "wood") if False else None
        for k in range(9):                                       # rod leaning over the edge
            g.box(5 + k // 2, 18 + k, 2 - k // 3 if False else 8 - (k // 2), 6 + k // 2, 19 + k, 9 - (k // 2), "bark.light") if False else None
        g.box(4, 18, 8, 6, 20, 10, "bark")
        for k in range(10):
            g.set(5 + k // 3, 20 + k, 8 - k // 2 + (0 if k > 3 else 0), "wood") if 8 - k // 2 >= 0 else None
    elif v == "B":                                               # crates and a net
        crate(g, 2, 18, 4, 6, 6, "wood")
        crate(g, 8, 18, 6, 5, 5, "wood")
        g.box(4, 24, 5, 6, 25, 7, "cloth")
        g.box(12, 18, 12, 14, 26, 14, "bark"); g.box(11, 26, 11, 15, 29, 15, "glow"); g.box(11, 29, 11, 15, 30, 15, "metal")
    else:                                                        # bench + lanterns
        g.box(1, 18, 14, 3, 21, 22, "bark"); g.box(W - 3, 18, 14, W - 1, 21, 22, "bark")
        wood_box(g, 1, 21, 14, W - 1, 23, 22, "wood", axis="z", width=2, seed=9)
        g.chamfer_box(3, 23, 16, 8, 25, 21, "cloth2", corner=1)
        for z in (2,):
            g.box(0, 24, z, 2, 27, z + 2, "glow"); g.box(W - 2, 24, z, W, 27, z + 2, "glow")
