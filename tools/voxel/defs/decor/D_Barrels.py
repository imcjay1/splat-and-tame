"""Barrels: A three barrels stacked in a pyramid, B one big barrel with a tap and a lid, C paint barrels, one
upright with a paint drip and one tipped over spilling a splat. 10 x 8 studs."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Barrels", "category": "prop", "tags": ["decor", "barrel", "solid"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"],
        "size": lambda p, t: (20, 24, 16) if p["variant"] != "B" else (12, 20, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        barrel(g, 5, 5, 4, 0, 11)
        barrel(g, 14, 6, 4, 0, 11)
        barrel(g, 9, 8, 4, 11, 21)
    elif v == "B":
        barrel(g, 6, 6, 5, 0, 16, "wood")
        g.box(5, 5, 0, 7, 6, 1, "metal")  # tap on the front (-Z)
        g.box(5, 4, 0, 7, 5, 1, "metal.shade")
        g.set(6, 3, 0, "metal.shade")
        g.box(4, 15, 4, 8, 16, 8, "wood.shade")
        g.set(5, 16, 5, "bark"); g.set(6, 16, 6, "bark")
    else:
        # C: paint barrels. One upright with a dripping lid rim, one lying on its side mouth-out with a spill.
        barrel(g, 5, 11, 4, 0, 11, "wood", "metal")
        g.cylinder(5, 11, 3, 10, 11, "flower_a")
        for x, ln in ((2, 5), (5, 8), (8, 4)):
            g.box(x, 10 - ln, 6, x + 2, 10, 7, "flower_a")
        g.paint(g.is_("flower_a") & (g.Y < 9), "flower_a")
        # lying barrel, axis along Z, front face (-Z) open and full of paint
        cy, cx = 5, 14
        for z in range(5, 15):
            t = (z - 5) / 9
            rr = 4.6 if 0.25 < t < 0.75 else 3.8
            m = ((g.X + .5 - cx) ** 2 + (g.Y + .5 - cy) ** 2 <= rr * rr) & (g.Z == z)
            g.fill(m, "wood")
        side = g.is_("wood") & (g.X >= 9)
        g.planks(side, ("wood", "wood.light", "wood", "wood.shade"), width=1, axis="x", seed=5)
        g.paint(side & ((g.Z == 6) | (g.Z == 13)), "metal")
        g.paint(side & (g.Z == 5), "wood.shade")
        mouth = ((g.X + .5 - cx) ** 2 + (g.Y + .5 - cy) ** 2 <= 9) & (g.Z == 5)
        g.fill(mouth, "flower_a")
        g.fill(((g.X + .5 - cx) ** 2 + (g.Y + .5 - cy) ** 2 <= 2.2) & (g.Z == 5), "flower_a.light")
        g.box(11, 0, 1, 18, 1, 5, "flower_a")      # paint glugging out onto the ground
        g.box(12, 1, 3, 17, 2, 5, "flower_a")
        splat(g, 14, 1, 0, 3.8, "flower_a", seed=3, arms=6)
