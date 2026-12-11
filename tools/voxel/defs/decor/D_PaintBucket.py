"""Paint buckets (the game is about paint): A upright bucket full of paint with a drip down the side and a brush
across the top, B tipped over with paint glugging out into a splat, C two stacked buckets in different colours.
Paint colour follows the palette (flower_a, cloth, accent). 8 studs wide."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PaintBucket", "category": "prop", "tags": ["decor", "paint"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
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
    g.set(x, y_top - length - 1, z, paint) if False else None


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        bucket(g, 8, 8, 0, 10, 6, "flower_a")
        g.paint(g.is_("metal") & (g.Y == 6), "metal.light") if False else None
        g.box(5, 10, 6, 11, 11, 10, "flower_a") if False else None
        for ang, ln in ((-1.6, 7), (0.2, 4), (2.2, 5)):
            x = int(8 + 6 * np.cos(ang) - 0.5); z = int(8 + 6 * np.sin(ang) - 0.5)
            g.box(x, 10 - ln, z, x + 2, 10, z + 1 if abs(np.sin(ang)) > 0.6 else z + 2, "flower_a")
        g.paint(g.is_("flower_a") & (g.Y == 9) & (((g.X ^ g.Z) & 1) == 0), "flower_a.light")
        # brush laid across the top: handle + ferrule + bristles
        g.box(2, 11, 7, 7, 12, 9, "wood")
        g.box(7, 11, 7, 10, 12, 9, "metal")
        g.box(10, 11, 7, 14, 12, 9, "flower_a")
        g.box(2, 10, 7, 3, 11, 9, "wood") if False else None
    elif v == "B":
        # lying bucket along X, mouth toward +X
        d2 = (g.Y + .5 - 5) ** 2 + (g.Z + .5 - 8) ** 2
        r = 4.6
        body = (d2 <= r * r) & (g.X >= 3) & (g.X < 12)
        g.fill(body, "metal")
        g.fill((d2 <= (r - 1.5) ** 2) & (g.X >= 11), "flower_a")
        g.paint(g.is_("metal") & (g.X == 11), "metal.light")
        g.paint(g.is_("metal") & (g.X == 6), "metal.shade")
        g.paint(g.is_("metal") & (g.X == 3), "metal.shade")
        g.box(11, 0, 6, 12, 1, 11, "flower_a") if False else None
        # glug out of the mouth, down to a splat on the ground
        g.box(12, 3, 6, 15, 4, 11, "flower_a")
        g.box(14, 1, 6, 17, 3, 11, "flower_a")
        splat(g, 18, 8, 0, 4.2, "flower_a", seed=5, arms=7)
        g.box(2, 5, 7, 3, 9, 9, "wood") if False else None
        g.set(4, 9, 8, "metal.light") if False else None
    else:
        bucket(g, 8, 8, 0, 8, 6, "flower_a")
        bucket(g, 8, 8, 8, 8, 5, "cloth", body="metal.light")
        g.fill((g.Y == 14) & ((g.X + .5 - 8) ** 2 + (g.Z + .5 - 8) ** 2 <= 9), "cloth")
        # drips from the upper tub over the lower one
        for ang, ln in ((-1.2, 6), (1.0, 4)):
            x = int(8 + 5 * np.cos(ang) - 0.5); z = int(8 + 5 * np.sin(ang) - 0.5)
            g.box(x, 15 - ln, z, x + 2, 15, z + 2, "cloth")
        g.box(8, 16, 7, 14, 17, 9, "wood") if False else None
        g.box(10, 15, 7, 14, 16, 9, "wood")
        g.box(14, 15, 7, 16, 16, 9, "flower_a") if False else None
