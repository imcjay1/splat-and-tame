"""Barrels: A three barrels stacked in a pyramid, B one big barrel with a tap and a lid, C paint barrels, one
upright with a paint drip and one tipped over spilling a splat. 10 x 8 studs."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Barrels", "category": "prop", "tags": ["decor", "barrel", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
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
        g.box(5, 5, 0, 7, 7, 1, None) if False else None
        g.box(5, 7, 0, 7, 8, 2, "metal") if False else None
        g.box(5, 5, 0, 7, 6, 1, "metal")  # tap on the front (-Z)
        g.box(5, 4, 0, 7, 5, 1, "metal.shade")
        g.set(6, 3, 0, "metal.shade")
        g.box(4, 15, 4, 8, 16, 8, "wood.shade")
        g.set(5, 16, 5, "bark"); g.set(6, 16, 6, "bark")
    else:
        barrel(g, 5, 5, 4, 0, 11, "flower_a", "metal")
        # paint rim and drip over the lid
        g.box(2, 11, 2, 9, 12, 9, "flower_a.light") if False else None
        for x, h in ((1, 5), (4, 7), (8, 3)):
            g.box(x, 11 - h, 0, x + 2, 10, 1, "accent") if False else None
        drips = ((2, 5), (5, 8), (7, 4))
        for x, h in drips:
            g.box(x, 10 - h, 0, x + 2, 10, 1, "cloth")
            g.set(x, 10 - h - 1, 0, "cloth.light") if False else None
        g.box(2, 10, 1, 9, 11, 9, "cloth") if False else None
        g.paint(g.Y == 10, "cloth") if False else None
        # tipped barrel on its side (axis along Z), lying at the right
        for z in range(4, 15):
            for (dx, dy, dr) in ((0, 0, 4),):
                pass
        side = ((g.X + .5 - 14) ** 2 + (g.Y + .5 - 4) ** 2 <= 17) & (g.Z >= 3) & (g.Z < 13)
        g.fill(side, "roof")
        g.paint(side & (g.Z == 4), "metal"); g.paint(side & (g.Z == 11), "metal")
        g.paint(side & (g.Z == 3), "roof.shade")
        g.paint(side & (g.Y == 7), "roof.light")
        # spilled paint out the mouth (front, -Z side): flat blob
        splat(g, 14, 1, 0, 3.4, "roof", seed=3, arms=5)
        splat(g, 14, 1, 0, 3.4, "roof", seed=3, arms=5)
