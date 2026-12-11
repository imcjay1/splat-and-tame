"""Wrecked storm kite: a big diamond kite brought down by the squall. Yellow sail with teal quarter panels, torn through,
on a cross of wooden spars, with its bow tail and line strewn across the ground. About 12 x 10 x 12 studs.
Variants: A nose-down in the turf and leaning, B snagged on a snapped post with the sail hanging, C flat and torn with
the line wound round a stake. No Neon. Anchor = bottom centre."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_WreckedKite", "category": "prop", "tags": ["storm", "decor"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "size": (24, 22, 24), "budget": 1400,
    "variants": {"A": {"k": "nose"}, "B": {"k": "snag"}, "C": {"k": "flat"}},
}


def sail(g, put, R, seed):
    """Diamond sail of half-size R in local (u, v); put(u, v, role) places a voxel. Quarters alternate cloth / cloth2,
    spars along both diagonals, a few torn holes."""
    rng = np.random.default_rng(g.seed + seed)
    holes = [(int(rng.integers(-R // 2, R // 2)), int(rng.integers(-R // 2, R // 2))) for _ in range(3)]
    for u in range(-R, R + 1):
        for v in range(-R, R + 1):
            if abs(u) + abs(v) > R:
                continue
            if any(abs(u - hu) + abs(v - hv) <= 1 for hu, hv in holes):
                continue
            if u == 0 or v == 0:
                put(u, v, "wood")
            elif abs(u) + abs(v) == R:
                put(u, v, "cloth.shade")
            else:
                put(u, v, "cloth" if (u > 0) == (v > 0) else "cloth2")


def tail(g, pts, y):
    """Bow tail along ground points: a 1-voxel line (ink) with alternating bows."""
    for n, (x, z) in enumerate(pts):
        g.set(x, y, z, "ink.light")
        if n % 3 == 1:
            r = "accent2" if (n // 3) % 2 else "accent"
            g.box(x - 1, y, z - 1, x + 2, y + 1, z + 2, r)
            g.set(x, y, z, "accent.shade" if r == "accent" else "accent2.shade")


def build(g, ctx):
    k = ctx.params["k"]
    if k == "nose":
        # vertical diamond in the x-y plane, leaning back (+z) one voxel per three rows, tip buried
        def put(u, v, r):
            x, y = 12 + u, 9 + v
            z = 10 + max(0, y) // 3
            if 0 <= y < g.H:
                g.set(x, y, z, r)
        sail(g, put, 9, 1)
        g.chamfer_box(9, 0, 8, 15, 1, 14, "soil.shade", corner=2)          # torn-up turf round the tip
        g.speckle(g.is_("soil.shade"), "grass.shade", 0.4, seed=3)
        tail(g, [(14 + int(round(2 * np.sin(i / 2.5))), 2 + i) for i in range(1, 9)]
             + [(16 + i, 10 + int(round(2 * np.cos(i / 2)))) for i in range(0, 7)], 0)
    elif k == "snag":
        g.box(3, 0, 3, 6, 15, 6, "wood.shade")                              # snapped post
        g.box(3, 15, 3, 5, 17, 6, "wood")
        g.box(5, 15, 4, 6, 16, 5, "wood.light")
        g.chamfer_box(1, 0, 1, 8, 1, 8, "rock", corner=2)

        def put(u, v, r):
            # hangs from the post top, sagging toward +x and down, sail plane along x-y at z 5
            x = 10 + u
            y = 12 + v - max(0, u) // 3
            if 0 <= y < g.H and 0 <= x < g.W:
                g.set(x, y, 6, r)
        sail(g, put, 7, 2)
        for i in range(6):                                                  # line from the post top to the sail
            g.set(5 + i, 16 - i // 2, 5, "ink.light")
        tail(g, [(12 + int(round(2 * np.sin(i / 2.2))), 8 + i) for i in range(0, 15)], 0)
    else:
        def put(u, v, r):
            g.set(11 + u, 1 if (u + v) % 5 else 2, 11 + v, r)              # flat, crumpled
        sail(g, put, 9, 3)
        g.box(20, 0, 19, 22, 5, 21, "wood")                                 # stake with the line wound on
        g.box(19, 2, 18, 23, 4, 22, "ink.light")
        for i in range(10):
            g.set(19 - i, 0, 19 - i // 3, "ink.light")
        tail(g, [(3 + i, 20 + int(round(1.5 * np.sin(i / 2)))) for i in range(0, 14)], 0)
