"""Grounded hot-air balloon baskets: A wicker basket with a burner and flame (glow) under a short rope cage, B basket
with a folded striped envelope heaped beside it, C basket with a low half-inflated dome envelope. Front is -Z."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_HotAirBasket", "category": "prop", "tags": ["decor", "balloon", "basket", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: {"A": (16, 26, 16), "B": (28, 14, 20), "C": (28, 30, 28)}[p["variant"]],
        "variants": {"A": {}, "B": {}, "C": {}}}


def basket(g, x0, z0, s, h):
    g.chamfer_box(x0, 0, z0, x0 + s, h, z0 + s, "wood", corner=1)
    g.paint(g.is_("wood") & (((g.X + g.Y) // 2) % 2 == 0) & (g.Y < h), "wood.shade")
    g.box(x0 + 1, h - 1, z0 + 1, x0 + s - 1, h, z0 + s - 1, None)
    g.box(x0 - 1, h - 2, z0 - 1, x0 + s + 1, h, z0, "bark"); g.box(x0 - 1, h - 2, z0 + s, x0 + s + 1, h, z0 + s + 1, "bark")
    g.box(x0 - 1, h - 2, z0, x0, h, z0 + s, "bark"); g.box(x0 + s, h - 2, z0, x0 + s + 1, h, z0 + s, "bark")
    g.box(x0, 2, z0 - 1, x0 + s, 3, z0, "bark.light")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v == "A":
        basket(g, 3, 3, 10, 8)
        for x, z in ((3, 3), (12, 3), (3, 12), (12, 12)):
            g.box(x, 8, z, x + 1, 17, z + 1, "cloth2" if False else "bark")
        g.box(3, 17, 3, 13, 18, 13, "bark.light")
        g.box(5, 18, 5, 11, 19, 11, "metal")
        g.box(7, 19, 7, 9, 22, 9, "metal")
        g.box(7, 22, 7, 9, 25, 9, "glow"); g.set(8, 25, 8, "glow")
    elif v == "B":
        basket(g, 2, 8, 10, 8)
        for i in range(7):
            for z in range(2, 17, 3):
                col = ["flower_a", "trim", "cloth", "trim"][((z // 3) + i) % 4]
                pass
        for k, (x0, z0, rx, rz) in enumerate(((17, 5, 5, 5), (20, 10, 5, 4), (15, 12, 4, 4))):
            g.ellipsoid(x0 + rx / 2, 4, z0 + rz / 2, rx, 4, rz, "flower_a")
        d = (g.X + .5 - 20) ** 2 + (g.Z + .5 - 9) ** 2
        g.paint(g.is_("flower_a") & (((g.X + g.Z) // 3) % 2 == 0), "trim")
        g.box(11, 5, 10, 16, 6, 11, "cloth")                     # ropes to the heap
        g.box(5, 8, 12, 7, 11, 14, "metal"); g.box(5, 11, 12, 7, 12, 14, "glow")
    else:
        basket(g, 9, 9, 10, 7)
        for x, z in ((9, 9), (18, 9), (9, 18), (18, 18)):
            g.box(x, 7, z, x + 1, 13, z + 1, "bark")
        d2 = (g.X + .5 - 14) ** 2 + (g.Z + .5 - 14) ** 2
        for y in range(12, 30, 2):
            r = 13.5 * np.sqrt(max(0.0, 1 - ((y - 21) / 9.0) ** 2)) if y >= 21 else 5.5 + (y - 12) * 0.9
            g.fill((d2 <= r * r) & (g.Y >= y) & (g.Y < y + 2), "cloth2" if ((np.arctan2(g.Z + .5 - 14, g.X + .5 - 14) * 4 / np.pi).astype(int) % 2 == 0).any() else "cloth2")
        ang = (np.arctan2(g.Z + .5 - 14, g.X + .5 - 14) * 6 / np.pi).astype(int) % 2
        g.paint(g.is_("cloth2") & (ang == 0), "trim")
        g.paint(g.is_("cloth2") & (g.Y > 26), "cloth2.light")
        g.fill((d2 <= 5.5 ** 2) & (g.Y == 12) , None) if False else None
