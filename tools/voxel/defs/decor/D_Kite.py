"""Kites on a post: A diamond kite on a short stick with a bow tail, B delta (arrowhead) kite with a long ribbon tail, C
box-and-bird kite. The kite plane is turned ~30 degrees toward the three-quarter view. At most 9 studs tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_Kite", "category": "prop", "tags": ["decor", "kite", "windy"], "island": "any",
        "islands": ISL, "size": (16, 18, 16), "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 8
    g.chamfer_box(cx - 2, 0, cz - 2, cx + 2, 2, cz + 2, "soil", corner=1)
    post(g, cx - 1, cz - 1, 2, 9, 2, "bark")
    g.box(cx - 2, 9, cz - 2, cx + 2, 10, cz + 2, "metal")
    cols = {"A": ["flower_a", "cloth", "accent2", "cloth2"], "B": ["cloth2", "flower_a", "accent2", "trim"],
            "C": ["cloth", "roof", "flower_b", "trim"]}[v]
    ky = 13
    if v == "A":
        for dy in range(-5, 6):
            half = 5 - abs(dy)
            for u in range(-half, half + 1):
                c = cols[(0 if u < 0 else 1) + (0 if dy < 0 else 2)]
                diag(g, cx, cz, u, ky + dy, c, 2)
        for dy in range(-5, 6):
            diag(g, cx, cz, 0, ky + dy, "wood", 1)
        for u in range(-4, 5):
            diag(g, cx, cz, u, ky, "wood", 1)
        for k in range(1, 7):                                   # tail
            g.set(cx + (k % 2) + 1, 12 - k + 1 if False else 8 - k, cz - 1 + (k // 3), "cloth" if k % 2 else "flower_a")
    elif v == "B":
        for dy in range(-5, 6):
            half = (5 - dy) // 2 + (1 if dy < 5 else 0)
            for u in range(-half, half + 1):
                diag(g, cx, cz, u, ky + dy, cols[(abs(u) + (dy + 5) // 4) % 4], 2)
        for dy in range(-5, 6):
            diag(g, cx, cz, 0, ky + dy, "wood", 1)
        for k in range(1, 9):
            g.set(cx - 1 + (k % 3), 8 - k + 0, cz, cols[k % 3])
    else:
        for dy in range(-3, 4):
            for u in range(-3, 4):
                diag(g, cx, cz, u, ky + dy, cols[(0 if u < 0 else 1) + (0 if dy < 0 else 2)], 2)
        for u in range(-3, 4):
            diag(g, cx, cz, u, ky + 4, "wood", 1); diag(g, cx, cz, u, ky - 4, "wood", 1)
        for dy in range(-3, 4):
            diag(g, cx, cz, -4, ky + dy, "wood", 1); diag(g, cx, cz, 4, ky + dy, "wood", 1)
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            diag(g, cx, cz, dx, ky + dy, "snow", 2)
        diag(g, cx, cz, 1, ky, "ink", 1)
        for k in range(1, 6):
            g.set(cx + 4 + (k % 2), 8 - k + 1, cz - 2, cols[k % 4]) if 8 - k + 1 > 0 else None
