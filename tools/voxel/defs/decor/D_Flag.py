"""Flag poles on a stone footing, kept short (9 studs): A long pennant, B swallowtail banner with a paint-drop
emblem, C square splat flag (the game's paint motif). The flag flies toward +X."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Flag", "category": "prop", "tags": ["decor", "flag"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (20, 19, 6),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    px, z = 2, 2
    g.chamfer_box(px - 2, 0, z - 2, px + 4, 2, z + 4, "stone", corner=1)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
    post(g, px, z, 2, 16, 2, "bark")
    g.box(px - 1, 16, z - 1, px + 3, 18, z + 3, "gold")
    g.set(px, 18, z, "gold.light")
    x0 = px + 2
    if v == "A":
        for i in range(15):
            half = int(round(3.4 * (1 - i / 15)))
            g.box(x0 + i, 12 - half, z, x0 + i + 1, 13 + half, z + 1, "roof")
        g.paint(g.is_("roof") & (g.X < x0 + 3), "roof.shade")
        g.paint(g.is_("roof") & (g.Y == 12), "roof.light")
        stripes(g, g.is_any("roof", "roof.light") & (g.X >= x0 + 5) & (g.X < x0 + 7), ["cloth"], 1, "x")
        stripes(g, g.is_any("roof", "roof.light") & (g.X >= x0 + 9) & (g.X < x0 + 11), ["cloth"], 1, "x")
    elif v == "B":
        g.box(x0, 9, z, x0 + 15, 16, z + 1, "flower_a")
        for k in range(4):
            g.box(x0 + 14 - k, 12 - (3 - k) // 2, z, x0 + 15, 13 + (3 - k) // 2, z + 1, None)
        g.paint(g.is_("flower_a") & (g.Y == 15), "flower_a.light")
        g.paint(g.is_("flower_a") & (g.Y == 9), "flower_a.shade")
        g.box(x0, 9, z, x0 + 1, 16, z + 1, "bark")
        for dx, dy in ((0, 0), (-1, 0), (1, 0), (0, -1), (-1, -1), (1, -1), (0, 1)):
            g.set(x0 + 6 + dx, 11 + dy, z, "trim")
        g.set(x0 + 6, 13, z, "trim")
    else:
        g.box(x0, 7, z, x0 + 13, 17, z + 1, "cloth")
        g.box(x0, 7, z, x0 + 1, 17, z + 1, "bark")
        g.paint(g.is_("cloth") & (g.Y == 16), "cloth.light")
        cx_, cy_ = x0 + 7, 12
        for dx in range(-5, 6):
            for dy in range(-5, 6):
                ang = np.arctan2(dy, dx)
                lim = 6 + 6 * max(0, np.cos(5 * ang / 2)) ** 2
                if dx * dx + dy * dy <= lim:
                    g.set(cx_ + dx, cy_ + dy, z, "flower_a")
        g.set(cx_ + 5, cy_ + 3, z, "flower_a"); g.set(cx_ - 4, cy_ - 4, z, "flower_a")
        g.set(cx_, cy_ + 1, z, "flower_a.light"); g.set(cx_ + 1, cy_ + 2, z, "flower_a.light")
