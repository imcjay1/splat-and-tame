"""Flag poles on a stone footing: A long pennant, B swallowtail banner with a paint-drop emblem, C square splat
flag (the game's paint motif). Pole 17 studs; flag flies toward +X. Footprint 10 x 3 studs."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Flag", "category": "prop", "tags": ["decor", "flag"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (20, 26, 6),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    px, z = 2, 2
    g.chamfer_box(px - 2, 0, z - 2, px + 4, 2, z + 4, "stone", corner=1)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
    post(g, px, z, 2, 23, 2, "bark")
    g.box(px - 1, 23, z - 1, px + 3, 25, z + 3, "gold")
    g.set(px, 25, z, "gold.light")
    fz = z
    x0 = px + 2
    if v == "A":
        for i in range(16):
            half = int(round(4.5 * (1 - i / 16)))
            g.box(x0 + i, 19 - half, fz, x0 + i + 1, 20 + half, fz + 1, "roof")
        g.paint(g.is_("roof") & (g.X < x0 + 3), "roof.shade")
        g.paint(g.is_("roof") & (g.Y == 19), "roof.light")
        stripes(g, g.is_("roof") & (g.X >= x0 + 5) & (g.X < x0 + 7), ["cloth"], 1, "x")
        stripes(g, g.is_any("roof", "roof.light") & (g.X >= x0 + 9) & (g.X < x0 + 11), ["cloth"], 1, "x")
    elif v == "B":
        g.box(x0, 15, fz, x0 + 15, 24, fz + 1, "flower_a")
        for k in range(5):  # swallowtail notch
            g.box(x0 + 14 - k, 31 + (k > 2) * 0, fz, x0 + 15, 32, fz + 1, None) if False else None
        for k in range(4):
            g.box(x0 + 15 - 1 - k, 19 - (3 - k) // 2, fz, x0 + 15, 20 + (3 - k) // 2, fz + 1, None)
        g.paint(g.is_("flower_a") & (g.Y == 23), "flower_a.light")
        g.paint(g.is_("flower_a") & (g.Y == 15), "flower_a.shade")
        g.box(x0, 15, fz, x0 + 1, 24, fz + 1, "bark")
        # paint-drop emblem
        for dx, dy in ((0, 0), (-1, 0), (1, 0), (0, -1), (-1, -1), (1, -1), (0, 1), (0, 2)):
            g.set(x0 + 6 + dx, 18 + dy, fz, "trim")
        g.set(x0 + 6, 21, fz, "trim")
        g.set(x0 + 6, 34, fz, "trim") if False else None
    else:
        g.box(x0, 12, fz, x0 + 13, 24, fz + 1, "cloth")
        g.box(x0, 12, fz, x0 + 1, 24, fz + 1, "bark")
        g.paint(g.is_("cloth") & (g.Y == 23), "cloth.light")
        cx_, cy_ = x0 + 7, 18
        for dx in range(-5, 6):
            for dy in range(-5, 6):
                ang = np.arctan2(dy, dx)
                lim = 6 + 6 * max(0, np.cos(5 * ang / 2)) ** 2
                if dx * dx + dy * dy <= lim:
                    g.set(cx_ + dx, cy_ + dy, fz, "flower_a")
        g.set(cx_ + 5, cy_ + 3, fz, "flower_a"); g.set(cx_ - 4, cy_ - 4, fz, "flower_a")
        g.set(cx_, cy_ + 1, fz, "flower_a.light"); g.set(cx_ + 1, cy_ + 2, fz, "flower_a.light")
