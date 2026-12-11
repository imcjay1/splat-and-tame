"""Painter's easels: A canvas with a splatter painting, B canvas with a painted hill-and-sun scene, C blank canvas
with a paint-pot stool and a palette. Canvas faces front (-Z). 10 studs wide, 14 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Easel", "category": "prop", "tags": ["decor", "easel", "paint"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
        "size": lambda p, t: (28, 32, 20) if p["variant"] == "C" else (20, 32, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = 10
    # legs: two front legs splayed slightly, one back leg
    for i in range(30):
        off = i // 10
        g.box(cx - 7 + off, i, 3, cx - 5 + off, i + 1, 5, "bark")
        g.box(cx + 5 - off, i, 3, cx + 7 - off, i + 1, 5, "bark")
    for i in range(26):
        g.box(cx - 1, i, 8 + (26 - i) // 4, cx + 1, i + 1, 10 + (26 - i) // 4, "bark.shade")
    g.box(cx - 6, 8, 2, cx + 6, 10, 5, "wood")  # ledge
    tone(g, top_layer(g.is_("wood")) & g.is_("wood"), "light")
    # canvas frame and board
    g.box(cx - 8, 11, 1, cx + 8, 29, 3, "wood.light")
    g.box(cx - 7, 12, 0, cx + 7, 28, 1, "trim")
    g.box(cx - 8, 28, 1, cx + 8, 30, 3, "bark")
    inner = (g.X >= cx - 7) & (g.X < cx + 7) & (g.Y >= 12) & (g.Y < 28) & (g.Z == 0)
    if v == "A":
        for (x, y, r, col) in ((cx - 3, 22, 3.4, "flower_a"), (cx + 3, 17, 3.0, "cloth"), (cx - 2, 15, 2.2, "flower_b"),
                               (cx + 4, 24, 2.0, "roof")):
            m = ((g.X + .5 - x) ** 2 + (g.Y + .5 - y) ** 2 <= r * r) & (g.Z == 0) & g.solid
            g.fill(m, col)
        g.paint(inner & (noise.hash3(g.X, g.Y, g.Z, 11) > 0.93), "leaf")
    elif v == "B":
        g.fill(inner & (g.Y >= 18), "window.light") if False else None
        g.paint(inner, "trim")
        hill = inner & (g.Y < 18 + np.round(3 * np.sin((g.X - cx) / 3.0)).astype(int))
        g.paint(hill, "leaf")
        g.paint(hill & (g.Y < 15), "leaf.shade")
        sun = ((g.X + .5 - (cx + 3)) ** 2 + (g.Y + .5 - 24) ** 2 <= 5.5)
        g.paint(inner & sun, "cloth")
        g.paint(inner & (g.X >= cx - 6) & (g.X < cx - 1) & (g.Y == 24) & ((g.X % 2) == 0), "flower_b.light") if False else None
        for x, y in ((cx - 5, 17), (cx - 2, 16), (cx + 2, 15)):
            g.set(x, y, 0, "flower_a")
    else:
        g.paint(inner, "trim")
        g.box(cx - 2, 20, 0, cx + 4, 21, 1, "flower_a")  # one begun stroke
        # stool: round, with a paint pot on top
        g.cylinder(23, 9, 3, 0, 7, "wood")
        g.paint(g.is_("wood") & (g.X > 19), "wood")
        g.cylinder(23, 9, 4, 7, 9, "wood.light")
        g.box(21, 9, 8, 25, 12, 10, "flower_a")
        g.box(21, 12, 8, 25, 13, 10, "flower_a.light")
        # palette leaning on the ledge
        g.chamfer_box(cx - 5, 10, 0, cx + 1, 12, 1, "wood.light", corner=1) if False else None
        for x, c in ((cx - 4, "flower_a"), (cx - 2, "cloth"), (cx, "flower_b")):
            g.set(x, 10, 1, c)
