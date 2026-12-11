"""Ground lanterns: A stacked-stone garden lantern with a glowing window and a mossy cap, B squat lantern on a
plinth with an accent roof, C a tall paper-style lantern in a frame. Glass is a separate Neon part."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_StoneLantern", "category": "prop", "tags": ["decor", "lantern", "light"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (12, 24, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 6
    if v == "A":
        g.chamfer_box(c - 4, 0, c - 4, c + 4, 3, c + 4, "stone", corner=2)
        g.box(c - 2, 3, c - 2, c + 2, 9, c + 2, "stone")
        g.chamfer_box(c - 4, 9, c - 4, c + 4, 15, c + 4, "stone", corner=1)
        for dz in (-1, 1):
            pass
        g.box(c - 2, 10, c - 4, c + 2, 14, c - 3, "glow")
        g.box(c - 2, 10, c + 3, c + 2, 14, c + 4, "glow")
        g.box(c - 4, 10, c - 2, c - 3, 14, c + 2, "glow")
        g.box(c + 3, 10, c - 2, c + 4, 14, c + 2, "glow")
        g.chamfer_box(c - 5, 15, c - 5, c + 5, 17, c + 5, "stone", corner=2)
        g.chamfer_box(c - 3, 17, c - 3, c + 3, 19, c + 3, "stone", corner=1)
        g.box(c - 1, 19, c - 1, c + 1, 21, c + 1, "stone")
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
        g.grass_cap("leaf", depth=1, drip=1, drip_chance=0.4, under=("stone", "stone.light", "stone.shade"))
        g.paint(g.is_any("leaf", "leaf.light", "leaf.shade") & (g.Y < 15), "stone")
    elif v == "B":
        g.chamfer_box(c - 5, 0, c - 5, c + 5, 4, c + 5, "stone", corner=2)
        g.box(c - 3, 4, c - 3, c + 3, 6, c + 3, "stone.shade")
        g.box(c - 3, 6, c - 3, c + 3, 13, c + 3, "glow")
        for dx, dz in ((-3, -3), (2, -3), (-3, 2), (2, 2)):
            g.box(c + dx, 6, c + dz, c + dx + 1, 13, c + dz + 1, "bark")
        g.box(c - 3, 12, c - 3, c + 3, 13, c + 3, "bark")
        for i, y in enumerate(range(13, 18)):
            r = 5 - i
            g.chamfer_box(c - r, y, c - r, c + r, y + 1, c + r, "roof", corner=1 if r > 2 else 0)
        g.paint(g.is_("roof") & (g.Y % 2 == 0), "roof.light")
        g.box(c - 1, 18, c - 1, c + 1, 20, c + 1, "accent")
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
    else:
        g.chamfer_box(c - 3, 0, c - 3, c + 3, 2, c + 3, "wood", corner=1)
        for dx, dz in ((-3, -3), (2, -3), (-3, 2), (2, 2)):
            g.box(c + dx, 2, c + dz, c + dx + 1, 20, c + dz + 1, "bark")
        g.chamfer_box(c - 2, 4, c - 2, c + 2, 18, c + 2, "glow", corner=1)
        for y in (4, 8, 12, 17):
            g.box(c - 3, y, c - 3, c + 3, y + 1, c + 3, "bark")
        g.chamfer_box(c - 4, 20, c - 4, c + 4, 22, c + 4, "roof", corner=1)
        g.chamfer_box(c - 2, 22, c - 2, c + 2, 24, c + 2, "roof.light", corner=0)
        g.paint(g.is_("bark") & (g.Y < 4), "wood")
