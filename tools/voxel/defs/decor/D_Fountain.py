"""Small stone fountains, 10 studs across: A round two-tier basin with a central spout, B square basin with a creature
(frog) spout, C paint fountain (basin of coloured paint, splash arc). Water is the `water` role (Glass part) except C,
which uses paint roles."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_Fountain", "category": "prop", "tags": ["decor", "fountain", "water", "solid"], "island": "any",
        "islands": ISL, "size": (20, 20, 20), "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = cz = 10
    d2 = (g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2
    liquid = "water" if v != "C" else "flower_a"
    if v == "B":
        g.chamfer_box(1, 0, 1, 19, 8, 19, "stone", corner=2)
        g.chamfer_box(3, 6, 3, 17, 8, 17, liquid, corner=1)
        g.paint(g.is_("stone") & (g.Y == 7), "stone.light")
        g.paint(g.is_("stone") & (g.Y < 2), "stone.shade")
        g.chamfer_box(7, 8, 7, 13, 12, 13, "stone", corner=1)
        # frog spout
        g.ellipsoid(10, 14, 10, 3, 2, 3, "leaf"); g.ellipsoid(10, 15, 9, 2.4, 1.6, 2, "leaf.light")
        for dx in (-2, 2):
            g.box(10 + dx - 1, 15, 8, 10 + dx + 1, 17, 10, "snow"); g.set(10 + dx, 16, 8, "ink")
        g.box(9, 13, 6, 11, 14, 7, "flower_a")
        g.box(10, 8, 5, 11, 13, 6, liquid) if False else None
        g.box(9, 9, 3, 11, 13, 4, liquid); g.box(9, 7, 3, 11, 9, 5, liquid)   # a thin stream off the front
    else:
        for (r, y0, y1) in ((9, 0, 7), (6, 7, 12)) if v == "A" else ((9, 0, 7), (3.2, 7, 14)):
            g.fill((d2 <= r * r) & (g.Y >= y0) & (g.Y < y1), "stone")
        g.paint(g.is_("stone") & (g.Y == 6), "stone.light")
        g.paint(g.is_("stone") & (g.Y < 2), "stone.shade")
        g.fill((d2 <= 7 * 7) & (g.Y >= 5) & (g.Y < 7), liquid)
        if v == "A":
            g.fill((d2 <= 4.2 ** 2) & (g.Y >= 10) & (g.Y < 12), liquid)
            g.fill((d2 <= 1.6 ** 2) & (g.Y >= 12) & (g.Y < 17), "stone")
            g.ellipsoid(10, 18, 10, 2.5, 1.5, 2.5, "stone.light")
            g.fill((d2 <= 1 ** 2) & (g.Y >= 18) & (g.Y < 19), liquid)
        else:
            g.fill((d2 <= 1.2 ** 2) & (g.Y >= 7) & (g.Y < 16), "gold")
            for k in range(8):                                  # splash arcs
                a = k * np.pi / 4
                for t in range(1, 7):
                    x = int(round(cx + np.cos(a) * t * 1.1)); z = int(round(cz + np.sin(a) * t * 1.1))
                    y = 16 + int(round(2.2 * t - 0.4 * t * t)) if False else 13 + int(round(1.6 * t - 0.22 * t * t * 1.4))
                    g.set(x, max(y, 7), z, ["flower_a", "cloth", "cloth2", "accent2"][k % 4])
