"""Flower pots: A terracotta pot with three tulips, B round pot with a flowering bush, C striped pot with a big
sunflower. 6 x 6 studs footprint, up to 9 studs tall. Anchor = bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_FlowerPot", "category": "prop", "tags": ["decor", "pot", "flowers"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (12, 18, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 6
    if v == "A":
        pot(g, c, c, 5, 0, 7, "roof")
        tulip(g, 4, 7, 5, 4, "flower_a")
        tulip(g, 7, 7, 4, 6, "flower_b")
        tulip(g, 6, 7, 7, 3, "accent")
        tuft(g, 3, 7, 7, 2, "leaf.shade")
        tuft(g, 8, 7, 7, 2, "leaf")
    elif v == "B":
        pot(g, c, c, 5, 0, 6, "stone")
        bush(g, c, 5, c, 5, 5, 5, "leaf", seed=3, dots="flower_a")
        g.speckle(g.is_("leaf") & (g.Y > 6), "flower_a", 0.12, seed=2)
        g.speckle(g.is_("leaf") & (g.Y > 6), "flower_b", 0.05, seed=5)
    else:
        pot(g, c, c, 5, 0, 7, "flower_a")
        stripes(g, g.is_any("flower_a", "flower_a.light", "flower_a.shade") & (g.Y < 5) & (g.Y > 0), ["flower_a", "trim"], 2, "y")
        g.box(c - 1, 7, c - 1, c + 1, 14, c + 1, "leaf")
        g.set(c + 1, 9, c, "leaf.light"); g.set(c - 2, 10, c, "leaf.light"); g.set(c + 1, 11, c - 1, "leaf.shade")
        g.box(c - 3, 13, c - 1, c + 3, 14, c + 1, None)  # head built below facing front (-Z)
        for dx in range(-3, 3):
            for dy in range(-3, 3):
                if (dx + .5) ** 2 + (dy + .5) ** 2 <= 11:
                    g.set(c + dx, 15 + dy, c - 2, "cloth" if (dx + .5) ** 2 + (dy + .5) ** 2 > 3.5 else "bark")
        g.box(c - 1, 14, c - 1, c + 1, 16, c - 1 + 1, "leaf.shade")
        g.box(c - 1, 14, c - 1, c + 1, 17, c, "bark")
