"""Market stalls with striped awnings and a counter: A fruit stall (crates of apples and oranges, scales), B flower
stall (buckets of blooms), C paint-seller's stall (rows of paint pots, a brush rack and a splat sign board).
Front is -Z. 14 studs wide, 6 deep, 13 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_MarketStall", "category": "building", "tags": ["decor", "stall", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (28, 28, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    # four posts
    for x in (1, W - 3):
        post(g, x, 1, 0, 24, 2, "bark")
        post(g, x, D - 4, 0, 26, 2, "bark")
    # counter box on the front
    wood_box(g, 2, 0, 1, W - 2, 8, 5, "wood", axis="x", width=2, seed=2)
    g.box(1, 8, 0, W - 1, 9, 6, "wood.light")
    # back shelf
    wood_box(g, 3, 10, D - 3, W - 3, 11, D - 1, "wood", axis="x", width=2, seed=3)
    # sloped striped awning: rises toward the back, front edge scalloped
    for i in range(6):
        y = 22 + i // 1
        z0 = i * 2
        g.box(0, y, z0, W, y + 1, z0 + 3, "flower_a")
    stripes(g, g.is_("flower_a"), ["flower_a", "trim"], 3, "x")
    # scallops on the front lip
    for x in range(0, W, 3):
        g.box(x, 21, 0, x + 3, 22, 1, "flower_a" if (x // 3) % 2 == 0 else "trim")
    g.set(0, 22, 0, None) if False else None
    tone(g, g.is_any("flower_a", "trim") & (g.Y == 27), "light")
    if v == "A":
        for i, (x, col) in enumerate(((4, "flower_a"), (11, "roof"), (18, "cloth"))):
            g.box(x, 9, 1, x + 6, 11, 5, "wood")  # crate lip
            g.box(x + 1, 10, 2, x + 5, 11, 4, None)
            for dx in range(1, 5, 2):
                for dz in (2, 3):
                    ball(g, x + dx + 0.5, 11, z_ := 1 + dz + 0.5 - 1, 1.5, col)
        g.box(24, 9, 2, 26, 11, 4, "metal")
        g.box(23, 11, 2, 27, 12, 4, "metal")
    elif v == "B":
        for i, (x, cols) in enumerate(((3, ("flower_a", "cloth")), (10, ("flower_b", "accent")), (17, ("roof", "flower_a")))):
            g.cylinder(x + 2, 3, 2.5, 9, 13, "metal")
            g.fill(((g.X + .5 - x - 2) ** 2 + (g.Z + .5 - 3) ** 2 <= 4) & (g.Y == 12), "leaf")
            for dx, dz, c2 in ((-1, 0, cols[0]), (1, 1, cols[1]), (0, -1, cols[0]), (2, 0, cols[1])):
                flower(g, x + 2 + dx - 1, 12, 3 + dz, 3 + (dx + dz) % 2 * 2, c2, "gold", leaf=False)
        for i, x in enumerate((6, 14, 22)):
            flower(g, x, 11, D - 3, 3, ("flower_a", "cloth", "flower_b")[i], "gold", leaf=False)
    else:
        for r_ in range(2):
            for i, x in enumerate(range(4, 24, 4)):
                col = ("flower_a", "cloth", "roof", "flower_b", "accent")[(i + r_) % 5]
                y0 = 9 if r_ == 0 else 11
                zz = 1 if r_ == 0 else D - 3
                if r_ == 1:
                    y0 = 11
                g.box(x, y0, zz, x + 3, y0 + 3, zz + 2 if r_ == 1 else zz + 3, "metal")
                g.box(x, y0 + 3, zz, x + 3, y0 + 4, zz + 2 if r_ == 1 else zz + 3, col)
                g.box(x, y0 + 2, zz, x + 3, y0 + 3, zz + 2 if r_ == 1 else zz + 3, col + ".shade") if False else None
        # sign board hanging from the awning front
        g.box(10, 17, 0, 18, 21, 1, "trim")
        g.box(10, 17, 0, 11, 21, 1, "bark"); g.box(17, 17, 0, 18, 21, 1, "bark")
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1)):
            g.set(14 + dx, 19 + dy, 0, "flower_a")
