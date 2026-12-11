"""Notice boards: A board under a little roof with pinned papers, B two panels with a paint-splat poster,
C A-frame corkboard. SURFACEGUI: the plain `trim` panel on the front (-Z) is a blank notice face (A 12x8, B 8x9 each,
C 12x9 at y 10..19)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_NoticeBoard", "category": "prop", "tags": ["decor", "notice", "surfacegui", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (28, 26, 8) if p["variant"] == "B" else (20, 26, 8),
        "variants": {"A": {}, "B": {}, "C": {}}}


def pins(g, x0, y0, x1, y1, z, n=5):
    cols = ["flower_a", "cloth", "cloth2", "accent"]
    for k in range(n):
        x = x0 + 1 + (k * 5) % max(1, x1 - x0 - 3)
        y = y0 + 1 + (k * 3) % max(1, y1 - y0 - 3)
        g.box(x, y, z, x + 3, y + 3, z + 1, cols[k % 4])
        g.set(x + 1, y + 2, z - 1, "metal")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    if v == "A":
        for x in (cx - 7, cx + 5):
            post(g, x, 3, 0, 17, 2, "bark")
        wood_box(g, cx - 8, 9, 3, cx + 8, 21, 5, "wood", axis="x", width=2, seed=1)
        g.box(cx - 6, 10, 2, cx + 6, 20, 3, "trim")             # blank notice face
        pins(g, cx - 6, 10, cx + 6, 20, 1, 4)
        for r in range(4):                                       # little roof
            g.box(cx - 9 + r, 21 + r, 1, cx + 9 - r, 22 + r, 7, "roof" if r % 2 == 0 else "roof.light")
        g.box(cx - 9, 21, 1, cx + 9, 22, 7, "roof.shade")
    elif v == "B":
        for x in (2, W // 2 - 1, W - 4):
            post(g, x, 3, 0, 20, 2, "bark")
        for x0 in (4, W // 2 + 1):
            wood_box(g, x0, 8, 3, x0 + 10, 22, 5, "wood", axis="x", width=2, seed=x0)
            g.box(x0 + 1, 9, 2, x0 + 9, 21, 3, "trim")
        splat(g, 9, 2, 14, 3, "flower_a", seed=3)
        g.box(6, 11, 1, 12, 18, 2, "flower_a.light")
        g.box(7, 12, 1, 11, 17, 2, "flower_a")
        g.box(W // 2 + 3, 10, 1, W // 2 + 7, 14, 2, "cloth")
        pins(g, W // 2 + 1, 15, W // 2 + 11, 21, 1, 3)
    else:
        for s in (0, 1):
            xx = cx - 7 if s == 0 else cx + 5
            for k in range(14):
                lean = k // 4
                g.box(xx, k, 2 + lean * (1 if s == 0 else 1), xx + 2, k + 1, 4 + lean, "bark")
        g.box(cx - 8, 9, 1, cx + 8, 11, 5, "wood.shade")
        wood_box(g, cx - 8, 10, 1, cx + 8, 22, 3, "wood", axis="x", width=2, seed=4)
        g.box(cx - 6, 11, 0, cx + 6, 21, 1, "trim")
        pins(g, cx - 6, 11, cx + 6, 21, 0, 5)
        g.box(cx - 3, 22, 1, cx + 3, 23, 3, "gold")
