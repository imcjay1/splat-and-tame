"""Tents, grounded: A ridge tent (rear wall, front flap tied open, 24 x 20 voxels), B dome tent (round, striped, door
slit), C striped marquee with a pointed roof and bunting trim. Entrance faces front (-Z)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_Tent", "category": "prop", "tags": ["decor", "tent", "shelter", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: {"A": (24, 20, 20), "B": (24, 18, 24), "C": (28, 28, 28)}[p["variant"]],
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    if v == "A":
        h = 16
        for y in range(h):
            half = max(1, int(round((h - y) * (W / 2 - 1) / h)))
            g.box(cx - half, y, 1, cx + half, y + 1, D - 1, "cloth" if (y // 2) % 2 == 0 else "cloth.light")
        # hollow interior, leaving side shells
        for y in range(h - 1):
            half = max(1, int(round((h - y) * (W / 2 - 1) / h))) - 2
            if half > 0:
                g.box(cx - half, y, 3, cx + half, y + 1, D - 1, None)
        g.box(cx - 3, 0, 1, cx + 3, 8, 3, None)               # door
        g.box(cx - 4, 0, 0, cx - 2, 9, 2, "flower_a"); g.box(cx + 2, 0, 0, cx + 4, 9, 2, "flower_a")  # tied flaps
        g.box(cx - 1, 15, 1, cx + 1, 18, D - 1, "wood")        # ridge pole
        g.box(cx - 1, 17, 0, cx + 1, 20, 1, "wood"); g.set(cx, 19, 0, "flower_a")
        g.paint(g.is_("cloth") & (g.Y == 0), "cloth.shade")
        for x in (1, W - 2):
            g.box(x, 0, 0, x + 1, 2, 1, "wood")
    elif v == "B":
        r = 11
        for y in range(r + 3):
            rr = np.sqrt(max(0, r * r - y * y)) * 1.0
            m = ((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2 <= rr ** 2) & (g.Y == y)
            g.fill(m, "cloth2" if (y // 3) % 2 == 0 else "trim")
        inner = ((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2 <= (r - 2.5) ** 2 - g.Y ** 2) & (g.Y < r - 2)
        g.fill(inner & (g.Y > 0), None)
        g.box(cx - 3, 0, 0, cx + 3, 8, cz - 6, None)
        g.paint(g.is_any("cloth2", "trim") & (g.X >= cx - 3) & (g.X < cx + 3) & (g.Z < cz - 8) & (g.Y < 9), "ink")
        g.box(cx - 1, 12, cz - 1, cx + 1, 17, cz + 1, "wood")
        g.box(cx - 1, 15, cz - 1, cx + 3, 17, cz, "flower_a")
        for k in range(8):
            a = k * 3.14159 / 4
            g.set(cx + int(round(10 * np.cos(a))), 0, cz + int(round(10 * np.sin(a))), "metal") if False else None
    else:
        for x in (0, W - 2):
            for z in (0, D - 2):
                post(g, x, z, 0, 14, 2, "wood")
        g.box(0, 0, 0, W, 1, D, "grass") if False else None
        g.box(0, 13, 0, W, 15, D, "flower_a")
        for i in range(0, W, 4):
            g.box(i, 13, 0, i + 2, 15, D, "trim")
        for r in range(12):
            inset = r + 1
            if W - 2 * inset < 2:
                break
            col = "flower_a" if (r // 2) % 2 == 0 else "trim"
            g.box(inset - 1, 14 + r, inset - 1, W - inset + 1, 15 + r, D - inset + 1, col)
        g.box(cx - 1, 26, cz - 1, cx + 1, 28, cz + 1, "gold")
        g.box(1, 0, 1, W - 1, 1, D - 1, "path")
        for i in range(0, W - 2, 4):                           # scalloped valance
            g.box(i + 1, 11, 0, i + 3, 13, 1, "cloth" if (i // 4) % 2 else "cloth2")
            g.set(i + 1, 10, 0, "cloth" if (i // 4) % 2 else "cloth2")
        g.box(cx - 3, 1, cz - 2, cx + 3, 4, cz + 2, "wood"); g.box(cx - 3, 4, cz - 2, cx + 3, 5, cz + 2, "cloth")
