"""Garden arches you can walk through (passage 4 studs wide, 8 tall, along Z): A wooden trellis arch smothered in
leaves and blooms, B plain white trellis arch with a pair of climbing roses, C stone arch with hanging vines and a
gold finial. Footprint 8 x 3 studs, 11 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_GardenArch", "category": "prop", "tags": ["decor", "arch", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (24, 26, 6),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    if v in "AB":
        role = "wood" if v == "A" else "trim"
        for x in (2, W - 4):
            g.box(x, 0, 1, x + 2, 17, 3, role)
            g.box(x, 0, 1, x + 2, 1, 3, role + ".shade")
        # stepped arch over the top
        for i, (x0, x1, y) in enumerate(((2, W - 2, 17), (4, W - 4, 18), (6, W - 6, 19), (8, W - 8, 20), (10, W - 10, 21))):
            g.box(x0, y, 1, x1, y + 1, 3, role)
        g.paint(g.is_(role) & (g.Y >= 17), role + ".light")
        # trellis diamonds
        for z in (1, 2):
            for y in range(3, 17, 3):
                for x in (2, W - 4):
                    g.set(x, y, z, None) if False else None
        if v == "A":
            m = g.is_any("wood", "wood.light", "wood.shade")
            # leaf mass on pillars and over the arch
            for x in (1, W - 5):
                bush(g, x + 2, 2, 2, 3.2, 8, 3.2, "leaf", seed=x, wobble=0.25)
            for x in range(3, W - 3, 3):
                bush(g, x + 1, 16, 2, 3, 3.5, 2.6, "leaf", seed=x + 7, wobble=0.25)
            lv = g.is_any("leaf", "leaf.light", "leaf.shade")
            g.speckle(lv, "flower_a", 0.13, seed=1)
            g.speckle(lv, "flower_b", 0.06, seed=2)
            g.fill(lv & (g.X > 7) & (g.X < W - 8) & (g.Y < 17), None)
        else:
            for x, sgn in ((2, 1), (W - 4, -1)):
                for y in range(1, 19, 2):
                    g.set(x + (1 if (y // 2) % 2 else 0), y, 0, "leaf")
            for (x, y) in ((3, 6), (2, 11), (W - 4, 8), (W - 3, 13), (4, 16), (W - 5, 18), (cx - 2, 21), (cx + 1, 21)):
                g.set(x, y, 0, "flower_a"); g.set(x + 1, y, 0, "flower_a.light") if False else None
                g.set(x, y + 1, 0, "flower_a.light")
            g.paint(g.is_("leaf"), "leaf")
    else:
        for x in (2, W - 5):
            g.chamfer_box(x - 1, 0, 0, x + 4, 3, D, "stone", corner=1)
            g.chamfer_box(x, 3, 1, x + 3, 18, 5, "stone", corner=1)
        g.chamfer_box(2, 18, 0, W - 2, 22, D, "stone", corner=1)
        g.chamfer_box(6, 22, 1, W - 6, 24, 5, "stone", corner=1)
        g.box(cx - 1, 24, 2, cx + 1, 26, 4, "gold")
        for (x, y) in ((6, 17), (7, 16), (W - 8, 17), (W - 9, 16)):
            g.set(x, y, 1, None) if False else None
        m = g.is_("stone")
        g.bricks(m, ("stone", "stone.light", "stone.shade"), 3, 2, seed=1)
        # hanging vines under the lintel and up the posts
        for x, ln in ((5, 5), (8, 3), (cx - 1, 6), (cx + 2, 4), (W - 9, 3), (W - 6, 5)):
            g.box(x, 18 - ln, 2, x + 1, 18, 3, "leaf")
            g.set(x, 18 - ln, 2, "leaf.shade")
            g.set(x + 1, 17, 2, "leaf.light") if False else None
        g.speckle(g.is_("stone") & (g.Y > 3), "leaf", 0.1, seed=3)
        for x in (1, W - 3):
            g.box(x, 3, 0, x + 2, 8, 1, "leaf")
            g.speckle(g.is_("leaf") & (g.Y > 4), "flower_a", 0.2, seed=2)
