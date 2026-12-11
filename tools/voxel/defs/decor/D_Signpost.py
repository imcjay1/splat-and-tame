"""Signposts with a blank SurfaceGui plate on the front (-Z): A post with two arrow boards and a plain plate,
B crossroads post with four arrow boards (plate on the main board), C big board on two posts (plate fills the board).
SURFACEGUI: the plain `wood.light` rectangle on the -Z face (A: 12x4 voxels at y 17..21; B: 10x3; C: 20x8) is the
face to cover with a SurfaceGui; keep it free of paint detail."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_Signpost", "category": "prop", "tags": ["decor", "sign", "surfacegui", "solid"], "island": "any",
        "islands": ISL, "size": lambda p, t: (28, 28, 8) if p["variant"] == "C" else (20, 28, 8),
        "variants": {"A": {}, "B": {}, "C": {}}}


def arrow(g, x0, x1, y, z, left, role="wood"):
    """Arrow board 3 voxels tall with a pointed end."""
    g.box(x0, y, z, x1, y + 3, z + 2, role)
    for k in range(2):
        xx = (x0 - 1 - k) if left else (x1 + k)
        g.box(xx, y + k, z, xx + 1, y + 3 - k, z + 2, role)
    g.paint(g.is_(role) & (g.Y == y + 2), role + ".light")
    g.paint(g.is_(role) & (g.Y == y), role + ".shade")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    g.chamfer_box(cx - 3, 0, 1, cx + 3, 2, 7, "stone", corner=1)
    if v == "A":
        post(g, cx - 1, 3, 2, 27, 2, "bark")
        wood_box(g, cx - 6, 17, 2, cx + 6, 22, 4, "wood", axis="x", width=2, seed=1)
        g.box(cx - 5, 18, 1, cx + 5, 21, 2, "wood.light")      # SurfaceGui plate (-Z face)
        arrow(g, cx - 6, cx + 6, 12, 2, False, "roof")
        arrow(g, cx - 5, cx + 5, 7, 2, True, "cloth")
        g.set(cx - 1, 27, 3, "gold"); g.set(cx, 27, 3, "gold")
    elif v == "B":
        post(g, cx - 1, 3, 2, 26, 2, "bark")
        g.box(cx - 2, 26, 2, cx + 2, 27, 6, "bark.light")
        wood_box(g, cx - 5, 18, 2, cx + 5, 22, 4, "wood", axis="x", width=2, seed=2)
        g.box(cx - 4, 19, 1, cx + 4, 21, 2, "wood.light")      # plate
        arrow(g, cx - 7, cx - 1, 13, 1, True, "roof")
        arrow(g, cx + 1, cx + 8, 9, 1, False, "cloth2")
        arrow(g, cx - 6, cx, 5, 4, True, "flower_a")
        arrow(g, cx, cx + 7, 23, 4, False, "accent2")
    else:
        for x in (4, W - 6):
            post(g, x, 3, 2, 24, 2, "bark")
            g.box(x, 24, 3, x + 2, 25, 5, "bark.light")
        wood_box(g, 2, 12, 2, W - 2, 25, 4, "wood", axis="x", width=3, seed=3)
        g.box(1, 11, 2, W - 1, 12, 4, "wood.shade"); g.box(1, 25, 2, W - 1, 26, 4, "wood.shade")
        g.box(5, 14, 1, W - 5, 23, 2, "wood.light")            # plate
        for x in (6, W - 7):
            g.set(x, 24, 1, "metal")
        for x in (8, 12, 16):
            flower(g, x, 2, 1, 3 + (x % 3), ["flower_a", "flower_b", "cloth2"][(x // 4) % 3])
