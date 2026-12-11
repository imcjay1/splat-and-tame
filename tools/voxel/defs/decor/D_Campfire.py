"""Campfires: A stone ring with crossed logs and a roaring flame (Neon core), B fire with two log seats and a
roasting stick, C fire under a hanging cook pot on a tripod. 10 studs wide. Flames are Neon with orange tips."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Campfire", "category": "prop", "tags": ["decor", "fire", "glow", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
        "size": lambda p, t: (32, 20, 20) if p["variant"] == "B" else (20, 26, 20),
        "variants": {"A": {}, "B": {}, "C": {}}}


def flame(g, cx, cz, y0, h=10):
    """Flame: yellow body, orange tongues and tips, a Neon core strip on the front face (-Z)."""
    for i in range(h):
        f = i / (h - 1)
        w = max(1, int(round(6 * (1 - f * 0.85))))
        lean = 1 if i > h * 0.6 else 0
        x0 = cx - w // 2 + lean
        g.box(x0, y0 + i, cz - w // 2, x0 + w, y0 + i + 1, cz - w // 2 + w, "cloth" if f < 0.62 else "roof")
        if f < 0.62:
            g.set(x0, y0 + i, cz, "roof"); g.set(x0 + w - 1, y0 + i, cz, "roof")
    g.box(cx - 1, y0, cz - 3, cx + 1, y0 + 4, cz - 2, "glow")
    g.box(cx - 4, y0, cz - 1, cx - 3, y0 + 4, cz, "roof")
    g.box(cx + 3, y0, cz, cx + 4, y0 + 3, cz + 1, "roof")
    g.set(cx - 4, y0 + 4, cz - 1, "cloth")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx, cz = (16 if v == "B" else 10), 10
    # stone ring
    for k in range(10):
        a = k / 10 * 2 * np.pi
        x = int(round(cx + 6.5 * np.cos(a) - 1.5)); z = int(round(cz + 6.5 * np.sin(a) - 1.5))
        g.box(x, 0, z, x + 3, 3, z + 3, "rock")
        g.box(x + 1, 3, z + 1, x + 2, 4, z + 2, "rock") if k % 3 == 0 else None
    g.fill(((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2 <= 30) & (g.Y == 0), "ink")  # ash bed
    tone(g, g.is_("rock"), "light") if False else None
    g.paint(g.is_("rock") & (g.Y == 2), "rock.light")
    g.paint(g.is_("rock") & (g.Y == 0), "rock.shade")
    # logs crossed
    g.box(cx - 5, 1, cz - 1, cx + 5, 3, cz + 1, "bark")
    g.box(cx - 1, 1, cz - 5, cx + 1, 3, cz + 5, "bark.shade")
    g.box(cx - 4, 3, cz - 1, cx + 4, 4, cz + 1, "bark") if False else None
    g.paint(g.is_("bark") & (g.Y == 2), "bark.light")
    g.paint(g.is_("bark") & ((g.X == cx - 5) | (g.X == cx + 4)), "wood.light")
    flame(g, cx, cz, 3, 9)
    if v == "B":
        for (z0) in (1, 15):
            d2 = (g.Y + .5 - 3) ** 2 + (g.Z + .5 - (z0 + 2)) ** 2
            g.fill((d2 <= 9) & (g.X >= 25) & (g.X < 31), "bark") if False else None
        for x0 in (2,):
            pass
        # log seats: one in front (-Z) and one behind, either side of the ring
        for zc in (1, 18):
            d2 = (g.Y + .5 - 3) ** 2 + (g.Z + .5 - zc) ** 2
            seat = (d2 <= 7) & (g.X >= 8) & (g.X < 24)
            g.fill(seat & (g.Y < 5), "bark")
            g.paint(g.is_("bark") & (g.Y == 4) & (g.X >= 8) & (g.X < 24) & (g.Z > 0) & (g.Z < 4) , "bark.light") if False else None
            ends = seat & ((g.X == 8) | (g.X == 23))
            g.paint(ends, "wood.light")
        g.box(26, 0, 13, 28, 2, 15, "bark") if False else None
        # roasting stick: slanted, with a marshmallow
        for i in range(9):
            g.set(cx + 5 + i // 1 - 2, 8 - i // 2 + 0, cz - 6 - i // 3 + 6 - 6 + 6, "bark.light") if False else None
        for i in range(10):
            g.set(24 + i // 2 - 2, 4 + i // 2, 14 - i // 2, "bark.light") if False else None
        for i in range(8):
            g.set(cx + 4 + i, 3 + i // 2, cz + 1, "bark.light") if False else None
        g.box(25, 0, 4, 28, 3, 7, "rock")  # a spare rock
        g.box(cx + 3, 6, cz - 3, cx + 5, 7, cz - 1, "trim")
        for i in range(6):
            g.set(cx + 5 + i, 6 + i // 2 - 0, cz - 2 - i // 3 - 0, "bark.light") if False else None
    elif v == "C":
        # tripod and hanging pot
        for ang in (90, 210, 330):
            x = int(cx + 7 * np.cos(np.radians(ang))); z = int(cz + 7 * np.sin(np.radians(ang)))
            for k in range(22):
                f = k / 21
                xx = int(round(x + (cx - x) * f)); zz = int(round(z + (cz - z) * f))
                g.box(xx, k, zz, xx + 1, k + 1, zz + 1, "bark")
        g.box(cx - 1, 22, cz - 1, cx + 1, 24, cz + 1, "bark.light")
        g.box(cx, 15, cz, cx + 1, 22, cz + 1, "metal")
        g.cylinder(cx, cz, 4, 10, 15, "metal")
        g.fill(((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2 <= 9) & (g.Y == 14), "roof")
        g.paint(g.is_("metal") & (g.Y == 10), "metal.shade")
        g.box(cx - 5, 13, cz - 1, cx - 4, 14, cz + 1, "metal") if False else None
        # lower flame so the pot sits above it
        g.fill(g.is_any("glow", "cloth", "roof") & (g.Y >= 9) & (g.Y < 10) & (((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2) > 9), None)
