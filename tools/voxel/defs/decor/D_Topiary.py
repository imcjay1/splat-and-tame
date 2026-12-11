"""Topiary in terracotta tubs: A tidy ball on a stem, B stacked cone (a leafy spruce), C creature-shaped topiary,
a sitting bunny-like critter with long ears (generic, not a pack creature). 6 studs wide, up to 13 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Topiary", "category": "prop", "tags": ["decor", "topiary"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (14, 26, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def leafy(g):
    m = g.is_any("leaf", "leaf.light", "leaf.shade") & (g.Y > 6)
    tone(g, top_layer(m) & m & (noise.hash3(g.X, g.Y, g.Z, g.seed + 1) < 0.5), "light")
    g.speckle(m, "leaf.shade", 0.1, seed=2)
    tone(g, bottom_layer(m) & m, "shade")


def build(g, ctx):
    v = variant(ctx)
    c = 7
    pot(g, c, c, 5, 0, 6, "roof")
    if v == "A":
        g.box(c - 1, 6, c - 1, c + 1, 12, c + 1, "bark")
        g.ellipsoid(c, 17, c, 6, 6, 6, "leaf")
        g.set(c, 23, c, "flower_a") if False else None
        leafy(g)
        g.speckle(g.is_any("leaf", "leaf.light") & (g.Y > 12), "flower_a", 0.06, seed=9)
    elif v == "B":
        g.box(c - 1, 6, c - 1, c + 1, 9, c + 1, "bark")
        for y0, r in ((8, 6), (13, 5), (18, 3.5)):
            for i in range(5):
                rr = r - i * 0.9
                if rr < 1:
                    break
                g.cylinder(c, c, rr, y0 + i, y0 + i + 1, "leaf")
        g.box(c - 1, 23, c - 1, c + 1, 25, c + 1, "leaf.light")
        g.set(c, 25, c, "gold") if False else None
        leafy(g)
    else:
        # sitting critter facing front (-Z): body, head, two long ears, tiny tail, eyes
        g.box(c - 1, 6, c - 1, c + 1, 8, c + 1, "bark")
        g.ellipsoid(c, 11.5, c + 1, 5, 4.5, 4.5, "leaf")
        g.ellipsoid(c, 18, c - 0.5, 3.8, 3.6, 3.4, "leaf")
        g.box(c - 3, 20, c, c - 1, 26, c + 2, "leaf")
        g.box(c + 1, 20, c, c + 3, 26, c + 2, "leaf")
        g.set(c - 2, 24, c, "flower_a") if False else None
        g.ellipsoid(c, 11, c + 5, 1.8, 1.8, 1.6, "leaf.light")
        leafy(g)
        for x in (c - 2, c + 1):
            g.set(x, 19, c - 3, "ink")
        g.set(c - 1, 17, c - 4, "flower_a") if False else None
        g.set(c, 17, c - 3, "flower_a"); g.set(c - 1, 17, c - 3, "flower_a")
        g.paint(g.is_any("leaf") & (g.Y >= 21) & (g.Z == c) & (g.X < c - 1), "flower_a.light") if False else None
