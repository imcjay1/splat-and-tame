"""Bird baths and a mini fountain: A stone pedestal bath with water and a tiny songbird, B bath with a lily pad and a
flower floating, C two-tier mini fountain with a water spout. Water is a Glass part. 7 studs wide, 11 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_BirdBath", "category": "prop", "tags": ["decor", "water", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 24, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 8
    g.chamfer_box(c - 5, 0, c - 5, c + 5, 2, c + 5, "stone", corner=2)
    g.chamfer_box(c - 3, 2, c - 3, c + 3, 4, c + 3, "stone", corner=1)
    g.chamfer_box(c - 2, 4, c - 2, c + 2, 11, c + 2, "stone", corner=1)
    g.chamfer_box(c - 3, 8, c - 3, c + 3, 9, c + 3, "stone.light", corner=1) if False else None
    if v in "AB":
        g.chamfer_box(c - 7, 11, c - 7, c + 7, 15, c + 7, "stone", corner=3, bottom=1)
        g.chamfer_box(c - 5, 13, c - 5, c + 5, 16, c + 5, None, corner=2)
        g.fill(((g.X + .5 - c) ** 2 + (g.Z + .5 - c) ** 2 <= 30) & (g.Y == 13), "water")
        g.paint(g.is_("stone") & (g.Y == 14) & ((g.X + g.Z) % 4 == 0), "stone.shade") if False else None
    else:
        g.chamfer_box(c - 7, 8, c - 7, c + 7, 11, c + 7, "stone", corner=3, bottom=1)
        g.chamfer_box(c - 5, 10, c - 5, c + 5, 12, c + 5, None, corner=2)
        g.fill(((g.X + .5 - c) ** 2 + (g.Z + .5 - c) ** 2 <= 30) & (g.Y == 10), "water")
        g.box(c - 1, 11, c - 1, c + 1, 16, c + 1, "stone")
        g.chamfer_box(c - 4, 15, c - 4, c + 4, 18, c + 4, "stone", corner=2, bottom=1)
        g.chamfer_box(c - 3, 17, c - 3, c + 3, 19, c + 3, None, corner=1)
        g.fill(((g.X + .5 - c) ** 2 + (g.Z + .5 - c) ** 2 <= 14) & (g.Y == 17), "water")
        g.box(c - 1, 18, c - 1, c + 1, 22, c + 1, "water")
        g.box(c - 2, 22, c - 2, c + 2, 23, c + 2, "water") if False else None
        g.set(c - 2, 21, c, "water"); g.set(c + 2, 21, c, "water")
    m = g.is_any("stone", "stone.light", "stone.shade", None) if False else g.is_("stone")
    g.bricks(m, ("stone", "stone.light", "stone.shade"), 3, 1, seed=1)
    g.paint(g.is_("stone") & (top_layer(g.solid)), "stone.light")
    g.speckle(g.is_("stone") & (g.Y < 5), "leaf", 0.12, seed=2)
    if v == "A":
        by = 14
        g.ellipsoid(c + 1, by + 1.8, c - 1, 2.4, 2, 2.2, "cloth")
        g.box(c - 1, by + 1, c + 1, c + 1, by + 3, c + 4, "cloth.shade") if False else None
        g.box(c, by + 1, c + 1, c + 3, by + 2, c + 4, "cloth.shade")
        g.box(c + 2, by + 2, c - 4, c + 3, by + 3, c - 3, "roof")
        g.set(c + 3, by + 3, c - 3, "ink") if False else None
        g.set(c, by + 3, c - 3, "ink"); g.set(c + 2, by + 3, c - 3, "ink") if False else None
    elif v == "B":
        g.fill(((g.X + .5 - (c - 1)) ** 2 + (g.Z + .5 - (c + 1)) ** 2 <= 7) & (g.Y == 14), "leaf")
        g.fill(((g.X + .5 - (c - 1)) ** 2 + (g.Z + .5 - (c + 1)) ** 2 <= 1) & (g.Y == 14), "flower_a")
        g.set(c - 1, 14, c + 1, "gold") if False else None
        g.fill(((g.X + .5 - (c + 3)) ** 2 + (g.Z + .5 - (c - 2)) ** 2 <= 3) & (g.Y == 14), "leaf.light")
        g.set(c + 3, 14, c - 2, "flower_b")
