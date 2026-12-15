"""H_Banner_A: Kaizen banner (pass 9), 5 x 15 studs: a timber pole with a gold finial and crossbar carrying a hanging
cloth in the hub's Kaizen colours (blue field, pink chevron hem, gold trim, a cream paint splat in the middle). No
Neon. Collision: a pole box in hub.py. Anchor = pole foot centre; the cloth hangs in the X-Y plane."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Banner",
    "category": "prop",
    "tags": ["hub", "decor", "banner"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (10, 30, 4),
    "budget": 300,
    "variants": {"A": {"field": "accent2", "hem": "accent"}, "B": {"field": "accent", "hem": "accent2"}},
}


def build(g, ctx):
    p = ctx.params
    W, Hh, D = g.shape
    cx = W // 2
    g.box(cx - 2, 0, 0, cx + 2, 1, 4, "stone")
    g.box(cx - 1, 1, 1, cx + 1, 28, 3, "wood")
    g.box(cx - 1, 28, 1, cx + 1, 30, 3, "cloth2")                     # finial
    g.box(0, 26, 1, W, 27, 3, "wood.dark")                             # crossbar
    g.box(0, 26, 1, 1, 28, 3, "cloth2")
    g.box(W - 1, 26, 1, W, 28, 3, "cloth2")
    # cloth: hangs from the crossbar on the front (z 0) of the pole, 10 wide, rows 9..26, chevron hem
    g.box(0, 10, 0, W, 26, 1, p["field"])
    for i in range(W):
        drop = abs(i - (W - 1) / 2.0)
        y_hem = int(9 - (4 - drop) * 0.75)
        g.box(i, max(y_hem, 4), 0, i + 1, 10, 1, p["hem"])
    g.paint(region(g, 0, 10, 0, W, 11, 1), "cloth2")                   # gold trim line above the hem
    g.paint(region(g, 0, 25, 0, W, 26, 1), "cloth2")
    # cream splat emblem
    dx, dy = g.X + 0.5 - W / 2.0, g.Y + 0.5 - 18.5
    ang = np.arctan2(dy, dx)
    r = np.sqrt(dx ** 2 + dy ** 2)
    blob = r < 2.6 * (1 + 0.22 * np.cos(ang * 5 + 0.4))
    g.paint(blob & (g.Z == 0) & (g.Y >= 13) & (g.Y < 24), "trim")
    g.paint((r < 0.9) & (g.Z == 0), p["hem"])
