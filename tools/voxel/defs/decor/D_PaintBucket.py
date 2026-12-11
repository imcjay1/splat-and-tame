"""Paint buckets (the game is about paint): A upright bucket full of paint with a drip down the side and a brush
across the top, B tipped over with paint glugging out into a splat, C two stacked buckets in different colours.
Paint colour follows the palette (flower_a, cloth, accent). 8 studs wide."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PaintBucket", "category": "prop", "tags": ["decor", "paint"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"],
        "size": lambda p, t: (16, 20, 16) if p["variant"] != "B" else (24, 14, 20),
        "variants": {"A": {}, "B": {}, "C": {}}}


def bucket(g, cx, cz, y0, h, r, paint, body="metal"):
    for y in range(y0, y0 + h):
        rr = r - 1 if y < y0 + 2 else r
        g.cylinder(cx, cz, rr, y, y + 1, body)
    ring = ((g.X + .5 - cx) ** 2 + (g.Z + .5 - cz) ** 2 <= (r - 1.5) ** 2) & (g.Y == y0 + h - 1)
    g.fill(ring, paint)
    g.paint(g.is_(body) & (g.Y == y0 + h - 1), body + ".light")
    g.paint(g.is_(body) & (g.Y == y0 + h - 4), body + ".shade")


def drip(g, cx, cz, r, y_top, length, paint, ang=0):
    x = int(round(cx + (r) * np.cos(ang) - 0.5)); z = int(round(cz + r * np.sin(ang) - 0.5))
    g.box(x, y_top - length, z, x + 2, y_top, z + 1, paint)


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        paint_tin(g, 8, 8, 0, 10, 6, "flower_a")
        for ang, ln in ((-1.55, 7), (0.1, 4), (2.3, 5)):
            x = int(8 + 6 * np.cos(ang) - 0.5); z = int(8 + 6 * np.sin(ang) - 0.5)
            g.box(x, 10 - ln, z, x + 2, 10, z + 1 if abs(np.sin(ang)) > 0.6 else z + 2, "flower_a")
        # wire handle: arch over the top
        for x in range(2, 14):
            y = 10 + int(round(3 * (1 - ((x - 7.5) / 6) ** 2)))
            g.set(x, y, 8, "metal")
        g.box(2, 9, 8, 3, 10, 9, "metal"); g.box(13, 9, 8, 14, 10, 9, "metal")
        # brush resting across the top of the arch
        g.box(3, 13, 6, 8, 14, 8, "wood"); g.box(8, 13, 6, 10, 14, 8, "metal"); g.box(10, 13, 6, 13, 14, 8, "flower_a")
    elif v == "B":
        d2 = (g.Y + .5 - 5) ** 2 + (g.Z + .5 - 8) ** 2
        r = 4.6
        body = (d2 <= r * r) & (g.X >= 3) & (g.X < 12)
        g.fill(body, "trim")
        g.paint(g.is_("trim") & (g.X < 5), "trim.shade")
        g.paint(g.is_("trim") & (g.X == 11), "metal.light")
        g.paint(g.is_("trim") & (g.X == 9), "metal")
        g.paint(g.is_("trim") & (g.X >= 5) & (g.X < 8) & (g.Y < 5), "flower_a.dark")
        g.fill((d2 <= (r - 1.5) ** 2) & (g.X >= 11), "flower_a")
        g.box(12, 3, 6, 15, 4, 11, "flower_a")
        g.box(14, 1, 6, 17, 3, 11, "flower_a")
        splat(g, 19, 8, 0, 4.2, "flower_a", seed=5, arms=7)
    else:
        paint_tin(g, 8, 8, 0, 8, 6, "flower_a")
        paint_tin(g, 8, 8, 8, 8, 5, "cloth2")
        for ang, ln in ((-1.2, 6), (1.0, 4)):
            x = int(8 + 5 * np.cos(ang) - 0.5); z = int(8 + 5 * np.sin(ang) - 0.5)
            g.box(x, 15 - ln, z, x + 2, 15, z + 2, "cloth2")
        g.box(10, 16, 7, 15, 17, 9, "wood"); g.box(15, 16, 7, 17, 17, 9, "flower_a")
