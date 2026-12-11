"""Swings: A a single plank swing under a log A-frame, B a double swing, C a tyre swing hanging from a bough beam.
Frame 12 studs wide, 12 tall. Ropes are cream, seats painted in palette colours."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Swing", "category": "prop", "tags": ["decor", "swing", "play"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"],
        "size": lambda p, t: (32, 28, 16) if p["variant"] == "B" else (24, 28, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    c = W // 2
    zc = 8
    # A-frames at each end: two splayed legs and the top beam
    for x in (3, W - 5):
        for i in range(26):
            o = (26 - i) // 8
        for sgn in (-1, 1):
            for i in range(26):
                o = int(round((26 - i) * 0.30))
                zz = zc + sgn * o - 1
                g.box(x, i, zz, x + 2, i + 1, zz + 2, "bark")
    g.paint(g.is_("bark") & (g.Y == 0), "bark.shade")
    g.box(2, 25, zc - 1, W - 2, 27, zc + 1, "wood")
    g.paint(g.is_("wood") & (g.Y == 26), "wood.light")
    seats = [c] if v != "B" else [c - 6, c + 6]
    for k, sx in enumerate(seats):
        if v == "C":
            g.box(sx, 13, zc, sx + 1, 25, zc + 1, "trim")
            g.box(sx - 1, 24, zc, sx + 2, 25, zc + 1, "trim")
            # tyre: a ring in the XY plane
            d2 = (g.X + .5 - (sx + .5)) ** 2 + (g.Y + .5 - 9) ** 2
            ring = (d2 <= 30) & (d2 >= 9) & (g.Z >= zc - 2) & (g.Z < zc + 3)
            g.fill(ring, "ink")
            g.paint(ring & (d2 > 22), "bark.shade")
        else:
            for x in (sx - 3, sx + 2):
                g.box(x, 9, zc, x + 1, 25, zc + 1, "trim")
            col = "flower_a" if k == 0 else "cloth"
            g.box(sx - 4, 7, zc - 2, sx + 4, 9, zc + 3, col)
            g.paint(g.is_(col) & (g.Y == 8), col + ".light")
            g.paint(g.is_(col) & (g.Y == 7), col + ".shade")
    # worn dirt patch under the seats
