"""Planters: A long window-box of flowers on legs, B stone trough with a clipped hedge and blooms, C half-barrel
with a flowering bush. A and B are 16 studs long (along X) so they can be set end to end; C is round."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Planter", "category": "prop", "tags": ["decor", "planter", "flowers"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"],
        "size": lambda p, t: (24, 14, 8) if p["variant"] in "AB" else (14, 14, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v == "A":
        wood_box(g, 1, 2, 1, W - 1, 6, D - 1, "wood", axis="x", width=3)
        g.box(1, 5, 1, W - 1, 6, D - 1, "bark")
        for x in (1, W - 3):
            g.box(x, 0, 1, x + 2, 2, D - 1, "bark")
        g.box(2, 5, 2, W - 2, 6, D - 2, "soil.shade")
        for i, x in enumerate(range(3, W - 3, 3)):
            hd = ("flower_a", "flower_b", "accent")[i % 3]
            flower(g, x, 6, 3 + (i % 2), 2 + (i % 3), hd, "gold" if i % 2 else "trim", leaf=False)
        g.speckle(g.is_("soil.shade") , "leaf", 0.0)
        for x in range(2, W - 2, 2):
            g.set(x, 6, 2 if x % 4 else 5, "leaf")
    elif v == "B":
        g.chamfer_box(0, 0, 0, W, 6, D, "stone", corner=1)
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
        g.box(1, 5, 1, W - 1, 6, D - 1, "soil.shade")
        g.chamfer_box(2, 6, 1, W - 2, 12, D - 1, "leaf", corner=1, top=1)
        m = g.is_("leaf")
        tone(g, top_layer(m) & m, "light")
        g.speckle(m, "leaf.shade", 0.2, seed=1)
        g.speckle(m & (g.Y > 7), "flower_a", 0.10, seed=2)
        g.speckle(m & (g.Y > 7), "flower_b", 0.06, seed=3)
    else:
        c = 7
        barrel(g, c, c, 6, 0, 8, "wood", "metal", lid=False)
        g.cylinder(c, c, 5, 7, 8, "soil.shade")
        bush(g, c, 7, c, 5.5, 5, 5.5, "leaf", seed=4)
        g.speckle(g.is_("leaf") & (g.Y > 8), "flower_a", 0.16, seed=6)
        g.speckle(g.is_("leaf") & (g.Y > 8), "flower_b", 0.06, seed=7)
