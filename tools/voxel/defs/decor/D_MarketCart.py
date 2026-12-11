"""Market carts on two wheels: A flower cart (buckets of blooms), B fruit cart with a striped awning, C pumpkin and
veg cart. 28 long (X) by 16 deep voxels, front (-Z) is the serving side, handles at the right."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_MarketCart", "category": "prop", "tags": ["decor", "cart", "market", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (28, 20, 16) if p["variant"] == "B" else (28, 14, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    for z in (0, D - 2):                                         # wheels on both sides
        wheel(g, 9, 5, 5, z, z + 2, rim="wood.shade", spoke="wood", hub="metal")
    g.box(8, 4, 1, 10, 6, D - 1, "metal")                        # axle
    wood_box(g, 2, 6, 3, 21, 8, D - 3, "wood", axis="x", width=2, seed=1)   # deck
    wood_box(g, 2, 8, 3, 21, 11, 5, "wood", axis="x", width=2, seed=2)      # front board
    wood_box(g, 2, 8, D - 5, 21, 11, D - 3, "wood", axis="x", width=2, seed=3)
    wood_box(g, 2, 8, 3, 4, 11, D - 3, "wood", axis="z", width=2, seed=4)
    wood_box(g, 19, 8, 3, 21, 11, D - 3, "wood", axis="z", width=2, seed=5)
    g.box(21, 7, 4, W - 1, 9, 6, "bark"); g.box(21, 7, D - 6, W - 1, 9, D - 4, "bark")   # handles
    g.box(W - 3, 7, 4, W - 1, 9, D - 4, "bark.light")
    g.box(14, 0, 6, 16, 6, 8, "bark") if False else None
    g.box(18, 0, 4, 20, 6, 6, "bark"); g.box(18, 0, D - 6, 20, 6, D - 4, "bark")        # prop legs
    if v == "A":
        cols = ["flower_a", "cloth", "cloth2", "accent2"]
        for i, x in enumerate((5, 10, 15)):
            for z in (5, 9):
                g.box(x, 8, z, x + 3, 9, z + 3, "metal")
                for dx in range(3):
                    for dz in range(3):
                        g.box(x + dx, 9, z + dz, x + dx + 1, 10 + (dx + dz + i) % 3, z + dz + 1, cols[(i + z + dx) % 4])
                flower(g, x + 1, 10, z + 1, 2, cols[(i + z) % 4])
    elif v == "B":
        for x in (3, 19):
            for z in (3, D - 5):
                g.box(x, 11, z, x + 2, 19, z + 2, "bark")
        for i in range(0, 20, 4):
            col = "flower_a" if (i // 4) % 2 == 0 else "trim"
            g.box(1 + i, 18, 1, 5 + i, 20, D - 1, col)
            g.box(1 + i, 17, 0, 5 + i, 18, 1, col + ".shade")
        for i, (x, z, c) in enumerate(((5, 6, "roof"), (9, 8, "flower_a"), (13, 6, "leaf"), (6, 10, "accent2"), (11, 10, "gold"), (15, 9, "cloth2"))):
            g.box(x, 8, z, x + 3, 9, z + 3, "wood.shade"); g.box(x, 9, z, x + 3, 11, z + 3, c)
            g.set(x + 1, 11, z + 1, c + ".light"); g.set(x + 1, 11, z + 1, c + ".light")
    else:
        for x, z, c, r in ((4, 5, "roof", 3), (10, 6, "roof", 4), (16, 5, "gold", 3), (7, 10, "roof", 3), (14, 10, "cloth2", 3)):
            g.ellipsoid(x + r / 2, 8 + r / 2, z + r / 2, r / 2 + 1, r / 2 + .5, r / 2 + 1, c)
            g.set(x + r // 2, 8 + r + 1, z + r // 2, "leaf"); g.set(x + r // 2, 8 + r + 2, z + r // 2, "bark")
