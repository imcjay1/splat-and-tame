"""Picnic blankets: A red-and-cream check blanket with a wicker basket and apples, B striped blanket with
cushions, a bottle and two cups, C round blanket with a birthday cake whose candle glows. 12 x 12 studs flat."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PicnicBlanket", "category": "prop", "tags": ["decor", "picnic"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (24, 14, 24),
        "variants": {"A": {}, "B": {}, "C": {}}}


def basket(g, x, y, z, w=8, d=6, h=5):
    g.chamfer_box(x, y, z, x + w, y + h, z + d, "wood", corner=1)
    g.planks(g.is_("wood") & (g.Y >= y), ("wood", "wood.light", "wood.shade", "wood"), width=1, axis="y", seed=3)
    g.box(x + 1, y + h, z + 1, x + w - 1, y + h + 1, z + d - 1, "trim") if False else None
    g.box(x + 1, y + h - 1, z + 1, x + w - 1, y + h, z + d - 1, "cloth.shade")
    g.box(x, y + h, z + d // 2 - 1, x + 1, y + h + 3, z + d // 2 + 1, "bark")      # handle
    g.box(x + w - 1, y + h, z + d // 2 - 1, x + w, y + h + 3, z + d // 2 + 1, "bark")
    g.box(x, y + h + 3, z + d // 2 - 1, x + w, y + h + 4, z + d // 2 + 1, "bark")


def build(g, ctx):
    v = variant(ctx)
    if v in "AB":
        g.box(1, 0, 1, 23, 1, 23, "flower_a")
        if v == "A":
            checker(g, g.is_("flower_a"), "flower_a", "trim", 3)
        else:
            stripes(g, g.is_("flower_a"), ["cloth", "flower_b", "accent", "flower_b"], 2, "x")
        # fringe: alternate edge voxels dropped
        for t in range(1, 23, 2):
            for (x, z) in ((t, 0), (t, 23), (0, t), (23, t)):
                g.set(x, 0, z, "trim")
        tone(g, g.is_any("flower_a", "trim", "cloth", "flower_b", "accent") & (g.X < 3), "shade") if False else None
    if v == "A":
        basket(g, 4, 1, 5, 9, 7, 5)
        for x, z in ((15, 6), (18, 10), (14, 13)):
            ball(g, x + 1, 2, z + 1, 1.6, "roof")
            g.set(x + 1, 4, z + 1, "bark") if False else None
        g.set(15, 4, 7, "leaf"); g.set(18, 4, 11, "leaf")
        g.chamfer_box(6, 1, 15, 14, 3, 21, "cloth", corner=1)   # folded napkin / bread board
        g.box(7, 3, 16, 13, 4, 20, "path")
        g.box(7, 3, 16, 13, 4, 18, "path.light") if False else None
    elif v == "B":
        g.chamfer_box(3, 1, 4, 11, 5, 11, "flower_b", corner=1, top=1)   # cushion
        g.chamfer_box(11, 1, 9, 19, 4, 17, "roof", corner=1, top=1)
        g.set(7, 5, 7, "trim"); g.set(15, 4, 13, "trim")
        g.box(16, 1, 4, 19, 8, 7, "leaf.shade")  # bottle
        g.box(17, 8, 5, 18, 10, 6, "leaf.shade")
        g.box(16, 4, 4, 19, 6, 7, "trim")
        for x, z in ((5, 16), (9, 17)):
            g.box(x, 1, z, x + 3, 4, z + 3, "metal")
            g.box(x + 1, 3, z + 1, x + 2, 4, z + 2, "roof.light")
    else:
        d2 = (g.X + .5 - 12) ** 2 + (g.Z + .5 - 12) ** 2
        g.fill((d2 <= 121) & (g.Y == 0), "cloth")
        g.paint(g.is_("cloth") & (d2 > 70) & (d2 < 100), "flower_a")
        g.paint(g.is_("cloth") & (d2 >= 100), "flower_b")
        g.paint(g.is_("cloth") & (d2 < 70) & (((g.X + g.Z) // 3) % 2 == 0), "cloth.light")
        g.cylinder(12, 12, 6, 1, 3, "trim")
        g.cylinder(12, 12, 4.5, 3, 6, "flower_a")
        g.paint(g.is_("flower_a") & (g.Y == 5), "trim")
        g.cylinder(12, 12, 4.5, 3, 4, "flower_b") if False else None
        for a in range(0, 360, 60):  # frosting beads
            x = int(12 + 5.5 * np.cos(np.radians(a))); z = int(12 + 5.5 * np.sin(np.radians(a)))
            g.set(x, 2, z, "flower_a")
        g.box(11, 6, 11, 13, 9, 13, "cloth.light")
        g.set(11, 9, 11, "glow"); g.set(12, 9, 12, "glow") if False else None
        g.box(11, 9, 11, 13, 10, 13, "glow")
        for x, z in ((5, 5), (18, 18)):
            g.chamfer_box(x - 2, 1, z - 2, x + 3, 4, z + 3, "roof", corner=1)
