"""Crackling pylon: a lattice steel tower on a slate footing, two crossarms hung with pale insulators and dangling cable
ends, and one Neon spark arcing between the upper arm tips. About 10 x 28 studs (S tier). Variants: A straight,
B with the lower arm snapped and hanging, C a short twin-arm mast with a warning band. One Neon run each. Anchor =
bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Pylon", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "size": (20, 56, 20), "budget": 2200,
    "variants": {"A": {"k": "tall", "h": 50}, "B": {"k": "broken", "h": 50}, "C": {"k": "mast", "h": 36}},
}


def lattice(g, h, base_half=5, top_half=2):
    """Four legs from a wide foot to a narrow head, horizontal girts every 6 rows and one diagonal per face per bay."""
    for y in range(3, h):
        t = (y - 3) / max(1, h - 3)
        a = int(round(base_half + (top_half - base_half) * t))
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.box(10 + sx * a - (1 if sx > 0 else 0), y, 10 + sz * a - (1 if sz > 0 else 0),
                      10 + sx * a + (0 if sx > 0 else 1), y + 1, 10 + sz * a + (0 if sz > 0 else 1), "metal")
        if (y - 3) % 6 == 0:
            g.box(10 - a, y, 10 - a, 10 + a, y + 1, 10 - a + 1, "metal.shade")
            g.box(10 - a, y, 10 + a - 1, 10 + a, y + 1, 10 + a, "metal.shade")
            g.box(10 - a, y, 10 - a, 10 - a + 1, y + 1, 10 + a, "metal.shade")
            g.box(10 + a - 1, y, 10 - a, 10 + a, y + 1, 10 + a, "metal.shade")
        else:
            ph = (y - 3) % 6
            off = int(round((2 * a - 1) * ph / 6))
            g.set(10 - a + off, y, 10 - a, "metal.shade")
            g.set(10 + a - 1 - off, y, 10 + a - 1, "metal.shade")
            g.set(10 - a, y, 10 + a - 1 - off, "metal.shade")
            g.set(10 + a - 1, y, 10 - a + off, "metal.shade")


def arm(g, y, half, broken=False):
    if broken:
        g.box(10 - half, y, 9, 10, y + 1, 11, "metal")
        for i in range(6):                                                   # snapped half hanging down
            g.box(11 + i // 3, y - i, 9, 12 + i // 3, y - i + 1, 11, "metal.shade")
        g.box(12, y - 8, 9, 14, y - 6, 11, "trim")
        ends = [10 - half]
    else:
        g.box(10 - half, y, 9, 10 + half, y + 1, 11, "metal")
        g.box(10 - half + 1, y + 1, 9, 10 + half - 1, y + 2, 11, "metal.shade")
        ends = [10 - half, 10 + half - 1]
    for x in ends:                                                           # insulator stacks and a cable end
        g.box(x, y - 3, 9, x + 1, y, 11, "trim")
        g.box(x, y - 2, 9, x + 1, y - 1, 11, "ice")
        for i in range(4):
            g.set(x + (1 if i > 1 else 0), y - 4 - i, 10, "ink.light")
    return ends


def build(g, ctx):
    k, h = ctx.params["k"], ctx.params["h"]
    g.chamfer_box(3, 0, 3, 17, 2, 17, "rock", corner=2)
    g.chamfer_box(4, 2, 4, 16, 3, 16, "stone", corner=2)
    g.speckle(g.is_("rock") & (g.Y == 1), "grass", 0.3, seed=1)
    if k == "mast":
        g.box(9, 3, 9, 11, h, 11, "metal")
        for y in range(6, h - 2, 5):
            g.box(8, y, 8, 12, y + 1, 12, "metal.shade")
        g.box(8, 12, 8, 12, 15, 12, "accent")
        g.box(8, 13, 8, 12, 14, 12, "ink")
        e1 = arm(g, h - 4, 7)
        arm(g, h - 12, 5)
    else:
        lattice(g, h - 4)
        g.box(8, h - 4, 8, 12, h, 12, "metal.shade")
        g.box(9, h, 9, 11, h + 2, 11, "accent")
        e1 = arm(g, h - 8, 9)
        arm(g, h - 20, 7, broken=(k == "broken"))
    # the spark: a Neon zig-zag arcing over the top between the upper arm tips
    a, b = e1[0], e1[-1]
    y0 = h - 7 if k != "mast" else h - 3
    pts = []
    for i, x in enumerate(range(a, b + 1)):
        t = (x - a) / max(1, b - a)
        pts.append((x, y0 + int(round(5 * np.sin(np.pi * t))) + (1 if i % 3 == 1 else 0)))
    for x, y in pts:
        if not g.solid[x, y, 10]:
            g.set(x, y, 10, "glow")
