"""Benches: A park bench with a backrest, B bench with a cushion and a pot of flowers at one end, C log bench.
8 studs long along X, facing front (-Z)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Bench", "category": "prop", "tags": ["decor", "bench", "seat", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (20, 16, 8),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v in "AB":
        for x in (1, W - 3):  # legs / arms
            wood_box(g, x, 0, 1, x + 2, 7, 7, "bark", axis="y", width=1)
            wood_box(g, x, 7, 1, x + 2, 10, 3, "bark", axis="y", width=1) if False else None
        wood_box(g, 0, 7, 0, W, 9, 6, "wood", axis="x", width=2, seed=1)      # seat
        g.box(0, 8, 2, W, 9, 3, "wood.shade") if False else None
        for z in (2, 4):
            g.paint(g.is_any("wood", "wood.light", "wood.shade") & (g.Z == z) & (g.Y == 8), "wood.shade")
        # back: two rails set back, with posts
        for x in (1, W - 3):
            g.box(x, 9, 5, x + 2, 16, 7, "bark")
        wood_box(g, 1, 10, 5, W - 1, 12, 7, "wood", axis="x", width=2, seed=2)
        wood_box(g, 1, 13, 5, W - 1, 15, 7, "wood", axis="x", width=2, seed=3)
        if v == "B":
            g.chamfer_box(4, 9, 1, 12, 11, 6, "cloth", corner=1)
            checker(g, g.is_("cloth"), "cloth", "cloth.light", 2)
            g.box(7, 11, 3, 9, 12, 4, "cloth.shade") if False else None
            pot(g, 17, 3, 2.5, 9, 12, "roof") if False else None
    else:
        d2 = (g.Y + .5 - 5) ** 2 + (g.Z + .5 - 4) ** 2
        log = (d2 <= 17) & (g.X >= 1) & (g.X < W - 1) & (g.Y < 8)
        g.fill(log, "bark")
        g.paint(g.is_("bark") & (g.Y == 7), "bark.light")
        g.paint(g.is_("bark") & ((g.X // 3) % 4 == 1) & (g.Y < 6), "bark.shade")
        ends = log & ((g.X == 1) | (g.X == W - 2))
        g.paint(ends, "wood.light")
        g.paint(ends & (d2 < 5), "wood")
        g.paint(ends & (d2 < 1.5), "wood.shade")
        for x in (3, W - 5):
            g.box(x, 0, 2, x + 2, 1, 6, "bark.shade")
        g.speckle(g.is_("bark") & (g.Y < 7), "leaf", 0.08, seed=2)
        # a sawn branch stub on the back
        g.box(W // 2 - 4, 4, 6, W // 2 - 2, 7, 8, "bark")
        g.box(W // 2 - 4, 6, 6, W // 2 - 2, 7, 8, "wood.light") if False else None
