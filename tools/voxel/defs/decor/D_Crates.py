"""Crate stacks: A pyramid of three crates, B two crates with a sack on top, C an open crate of apples with its
lid leaning on it. 10 x 6 studs. Placed individually; rotate 90 degrees for variety."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Crates", "category": "prop", "tags": ["decor", "crate", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (20, 22, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def sack(g, x, y, z, w=7, d=6, h=6):
    g.chamfer_box(x, y, z, x + w, y + h, z + d, "cloth", corner=1, top=1, bottom=1)
    g.box(x + 2, y + h, z + 2, x + w - 2, y + h + 1, z + d - 2, "cloth.shade")
    g.box(x + 1, y + h - 2, z, x + w - 1, y + h - 1, z + 1, "bark")  # tie
    bevel_tone(g, g.is_("cloth"))


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        crate(g, 1, 0, 3, 9)
        crate(g, 10, 0, 2, 9)
        crate(g, 5, 9, 3, 8)
    elif v == "B":
        crate(g, 1, 0, 2, 10, 10)
        crate(g, 12, 0, 4, 7, 7)
        sack(g, 2, 10, 3, 7, 6, 6)
        sack(g, 11, 7, 5, 6, 5, 5) if False else None
    else:
        crate(g, 2, 0, 3, 10, 7)
        g.box(3, 5, 4, 11, 7, 12, None)  # hollow
        g.box(3, 5, 4, 11, 6, 12, "soil.shade") if False else None
        for x, z, c in ((3, 4, "flower_a"), (6, 5, "flower_a"), (9, 4, "flower_a"), (4, 8, "flower_a"), (7, 9, "flower_a"),
                        (10, 8, "flower_a"), (5, 6, "roof"), (8, 6, "flower_a")):
            ball(g, x + 1, 7, z + 1, 1.6, c)
        g.set(7, 9, 7, "leaf"); g.set(7, 10, 7, "bark")
        # lid leaning on the front-right
        for i in range(8):
            g.box(13 + i // 3, 1 + i, 5, 15 + i // 3, 2 + i, 12, "wood.light")
        g.paint(g.is_("wood.light") & (g.X >= 13), "wood")
