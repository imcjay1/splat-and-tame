"""Crates with paint pots: A two stacked crates with a tin on top, B three crates in a step with several pots and a
spill, C open crate packed with paint tins and a brush jar. About 12 studs across."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_PaintCrates", "category": "prop", "tags": ["decor", "crate", "paint", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (24, 22, 16) if p["variant"] != "C" else (20, 16, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v == "A":
        crate(g, 3, 0, 3, 10, 10, "wood")
        crate(g, 4, 10, 4, 8, 8, "wood")
        paint_tin(g, 8, 8, 18, 4, 2, "flower_a")
        crate(g, 14, 0, 6, 8, 8, "wood")
        paint_tin(g, 16, 8, 8, 4, 2, "cloth2"); paint_tin(g, 20, 10, 8, 4, 2, "accent2")
        splat(g, 12, 4, 0, 2, "cloth", seed=2)
    elif v == "B":
        crate(g, 1, 0, 3, 8, 8, "wood")
        crate(g, 9, 0, 3, 8, 8, "wood")
        crate(g, 5, 8, 4, 8, 8, "wood")
        for x, z, c in ((3, 5, "flower_a"), (11, 5, "cloth"), (7, 11, "cloth2"), (11, 8, "accent2")):
            paint_tin(g, x + 1, z + 1, 8 if x != 7 else 16, 4, 2, c)
        splat(g, 18, 9, 0, 3, "flower_a", seed=5)
        paint_tin(g, 19, 3, 0, 4, 2, "leaf")
    else:
        g.box(1, 0, 3, 19, 10, 13, "wood")
        g.paint(g.is_("wood") & (g.Y % 4 == 0), "wood.shade")
        g.box(2, 3, 4, 18, 10, 12, None)
        g.box(1, 9, 3, 19, 10, 13, "wood.light"); g.box(2, 9, 4, 18, 10, 12, None)
        for i, (x, c) in enumerate(((4, "flower_a"), (8, "cloth"), (12, "accent2"), (16, "cloth2"))):
            paint_tin(g, x, 8, 3, 7, 2, c)
        g.box(9, 10, 6, 11, 15, 8, "wood.light") if False else None
        pot(g, 14, 6, 2, 3, 9, "metal", soil=False)
        for dx, c in ((-1, "flower_a"), (1, "cloth"), (0, "accent2")):
            g.box(14 + dx, 9, 6, 15 + dx, 14 - abs(dx), 7, "wood")
            g.set(14 + dx, 14 - abs(dx), 6, c)
