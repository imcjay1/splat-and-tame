"""Beehives: A straw skep on a wooden stand, B stacked box hive with a gabled lid, C skep on a tripod with a cloud of
bees. Bees are single gold-and-ink voxel pairs. 7 studs wide, 11 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Beehive", "category": "prop", "tags": ["decor", "bees", "hive"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 24, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def skep(g, cx, cz, y0, rows=7, base=5):
    for i in range(rows):
        r = base - [0, 0, 0, 1, 1, 2, 3][i] if i < 7 else 1
        g.cylinder(cx, cz, max(1.3, r), y0 + i * 2, y0 + i * 2 + 2, "cloth")
        if i % 2 == 0:
            g.cylinder(cx, cz, max(1.3, r), y0 + i * 2 + 1, y0 + i * 2 + 2, "cloth.shade")
        else:
            g.cylinder(cx, cz, max(1.3, r), y0 + i * 2, y0 + i * 2 + 1, "cloth.light") if False else None
    # entrance (front, -Z): dark arch
    g.box(cx - 1, y0 + 1, cz - base - 1, cx + 1, y0 + 4, cz - base + 2, None) if False else None
    g.fill((g.X >= cx - 1) & (g.X < cx + 1) & (g.Y >= y0 + 1) & (g.Y < y0 + 4) & (g.Z < cz - base + 3) & (g.Z >= cz - base - 1), "ink")


def bee(g, x, y, z):
    g.set(x, y, z, "gold")
    g.set(x + 1, y, z, "ink")
    g.set(x, y + 1, z, "trim")


def build(g, ctx):
    v = variant(ctx)
    c = 8
    if v == "A":
        wood_box(g, c - 6, 4, c - 6, c + 6, 6, c + 6, "wood", axis="x", width=2, seed=1)
        for x, z in ((c - 6, c - 6), (c + 4, c - 6), (c - 6, c + 4), (c + 4, c + 4)):
            g.box(x, 0, z, x + 2, 4, z + 2, "bark")
        skep(g, c, c, 6)
        bee(g, 2, 8, 3); bee(g, 12, 11, 4); bee(g, 13, 6, 10)
    elif v == "B":
        g.box(c - 6, 0, c - 6, c + 6, 3, c + 6, "stone")
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 3, 1)
        for i, y in enumerate((3, 9, 15)):
            wood_box(g, c - 5, y, c - 5, c + 5, y + 6, c + 5, "cloth", axis="y", width=1, seed=i)
            g.box(c - 6, y + 5, c - 6, c + 6, y + 6, c + 6, "wood") if False else None
            g.box(c - 5, y + 5, c - 5, c + 5, y + 6, c + 5, "cloth.shade") if i else None
        g.box(c - 2, 4, c - 6, c + 2, 5, c - 5, "ink")  # entrance slot on front
        g.box(c - 3, 3, c - 7, c + 3, 4, c - 5, "wood")  # landing board
        for i in range(5):
            g.box(c - 6, 21 + i, c - 5 + i, c + 6, 22 + i, c + 5 - i, "roof") if (c - 5 + i) < (c + 5 - i) else None
        g.paint(g.is_("roof") & (g.Y % 2 == 0), "roof.light")
        bee(g, 1, 12, 5); bee(g, 13, 16, 3)
    else:
        for ang in (90, 210, 330):
            x = int(c + 5 * np.cos(np.radians(ang))); z = int(c + 5 * np.sin(np.radians(ang)))
            for k in range(9):
                f = k / 8
                g.box(int(c + (x - c) * (1 - f * 0.3)) - 1 if False else int(round(c + (x - c) * (1 - f * 0.5))) - 1, k,
                      int(round(c + (z - c) * (1 - f * 0.5))) - 1, int(round(c + (x - c) * (1 - f * 0.5))) + 1, k + 1,
                      int(round(c + (z - c) * (1 - f * 0.5))) + 1, "bark")
        g.chamfer_box(c - 4, 8, c - 4, c + 4, 9, c + 4, "wood", corner=1)
        skep(g, c, c, 9, rows=7, base=4)
        for p in ((1, 12, 2), (13, 15, 4), (3, 18, 12), (12, 10, 12), (7, 22, 1), (14, 20, 8), (2, 14, 8)):
            bee(g, *p)
