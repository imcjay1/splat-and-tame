"""Wind chimes under a ring: A bamboo-like tubes of four lengths on a hanging ring bracket, B metal tubes with a
glass drop (water role) and a clapper, C shells and stars on strings under a wooden disc. Hangs from a short post
(9 studs tall at most)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_Windchime", "category": "prop", "tags": ["decor", "chime", "windy"], "island": "any",
        "islands": ISL, "size": (16, 18, 16), "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 8
    g.chamfer_box(cx - 2, 0, cz - 2, cx + 2, 2, cz + 2, "soil", corner=1)
    post(g, cx - 1, cz - 1, 2, 17, 2, "bark")
    g.box(cx - 1, 15, cz - 1, cx + 7, 17, cz + 1, "bark"); g.box(cx + 5, 12, cz - 1, cx + 7, 15, cz + 1, "bark.light")
    ax, az = cx + 6, cz                                         # hang point
    g.box(ax - 3, 11, az - 3, ax + 3, 12, az + 3, "wood") if v == "C" else g.box(ax - 3, 11, az - 3, ax + 4, 12, az + 4, "gold" if v == "B" else "wood")
    n = 6
    for i in range(n):
        a = i * 2 * np.pi / n
        x = int(round(ax + 2.2 * np.cos(a))) ; z = int(round(az + 2.2 * np.sin(a)))
        ln = [6, 9, 5, 8, 7, 10][i]
        if v == "A":
            g.box(x, 11 - ln, z, x + 1, 11, z + 1, "leaf" if i % 2 else "leaf.light")
            g.set(x, 11 - ln, z, "leaf.shade") if False else None
            g.set(x, 11 - 2 if ln > 6 else 9, z, "gold")
        elif v == "B":
            g.box(x, 11 - ln, z, x + 1, 11, z + 1, "metal" if i % 2 else "metal.light")
            g.set(x, 11 - ln, z, "metal.shade")
        else:
            g.box(x, 11 - ln + 3, z, x + 1, 11, z + 1, "bark.light")
            col = ["flower_a", "snow", "cloth", "gold", "cloth2", "accent2"][i]
            g.box(x - 1, 11 - ln, z - 1, x + 2, 11 - ln + 3, z + 2, col) if i % 2 == 0 else g.box(x, 11 - ln, z, x + 1, 11 - ln + 3, z + 1, col)
    g.box(ax, 3, az, ax + 1, 11, az + 1, "metal.shade" if v != "C" else "bark.shade") if False else None
    g.box(ax - 1, 4 if v != "B" else 3, az - 1, ax + 1, 6 if v != "B" else 5, az + 1, "gold" if v != "B" else "water")
    g.box(ax, 6, az, ax + 1, 11, az + 1, "bark.shade")
