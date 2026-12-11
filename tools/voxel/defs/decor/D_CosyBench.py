"""Cosy benches with planters: A bench flanked by two flower planters, B bench under a small trellis with a climbing
vine and a blanket, C bench with a planter box behind it and a cushion. 12 studs long (X), front faces -Z."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_CosyBench", "category": "prop", "tags": ["decor", "bench", "planter", "seat", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (24, 18, 10) if p["variant"] != "B" else (24, 24, 10),
        "variants": {"A": {}, "B": {}, "C": {}}}


def planter(g, x, z, w, d, flowers, cols):
    wood_box(g, x, 0, z, x + w, 5, z + d, "wood", axis="x", width=2, seed=x)
    g.box(x + 1, 5, z + 1, x + w - 1, 6, z + d - 1, "soil")
    for i, f in enumerate(flowers):
        flower(g, x + 1 + (i * 3) % (w - 2), 6, z + 1 + (i % 2) * (d - 3 if d > 4 else 0), f, cols[i % len(cols)])


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v == "A":
        planter(g, 0, 2, 5, 6, [3, 4, 3, 4], ["flower_a", "cloth2"])
        planter(g, W - 5, 2, 5, 6, [4, 3, 4, 3], ["cloth", "flower_b"])
        for x in (7, W - 9):
            wood_box(g, x, 0, 3, x + 2, 7, 7, "bark", axis="y", width=1)
        wood_box(g, 6, 7, 2, W - 6, 9, 8, "wood", axis="x", width=2, seed=2)
        wood_box(g, 6, 9, 6, W - 6, 15, 8, "wood", axis="x", width=2, seed=3)
        g.box(8, 9, 6, W - 8, 11, 8, "wood.shade") if False else None
    elif v == "B":
        for x in (7, W - 9):
            wood_box(g, x, 0, 3, x + 2, 7, 7, "bark", axis="y", width=1)
        wood_box(g, 4, 7, 2, W - 4, 9, 8, "wood", axis="x", width=2, seed=4)
        g.chamfer_box(8, 9, 3, W - 8, 11, 7, "cloth", corner=1)
        checker(g, g.is_("cloth"), "cloth", "cloth.light", 2)
        for x in (3, W - 5):                                    # trellis posts
            g.box(x, 0, 7, x + 2, 22, 9, "bark")
        g.box(3, 21, 7, W - 3, 23, 9, "bark.light")
        for x in range(5, W - 5, 4):
            g.box(x, 9, 8, x + 1, 21, 9, "wood")
        for y in range(11, 21, 4):
            g.box(5, y, 8, W - 5, y + 1, 9, "wood")
        for k, (x, y) in enumerate(((6, 12), (9, 15), (13, 13), (16, 17), (11, 19), (7, 18), (17, 11))):
            g.box(x, y, 7, x + 3, y + 2, 9, "leaf")
            if k % 2 == 0:
                g.set(x + 1, y + 1, 6, ["flower_a", "cloth", "cloth2", "flower_b"][k % 4])
    else:
        for x in (3, W - 5):
            wood_box(g, x, 0, 2, x + 2, 7, 6, "bark", axis="y", width=1)
        wood_box(g, 2, 7, 1, W - 2, 9, 7, "wood", axis="x", width=2, seed=5)
        g.chamfer_box(7, 9, 2, 15, 11, 6, "cloth2", corner=1)
        planter(g, 1, 6, W - 2, 4, [4, 5, 3, 5, 4, 3], ["flower_a", "cloth", "accent2", "cloth2"])
        g.box(2, 9, 6, W - 2, 10, 7, "wood.shade") if False else None
