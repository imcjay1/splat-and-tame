"""Turf bank seal (pass 7, holes7): the missing side of a ground tile closed by a small stepped bank, W wide (X) by H
high, its back (+Z) on the tile's side plane and its steps running down and out (-Z) to the ground in front.

Ground tiles (T_Ground_Flat, C_Ground_*, X_Ground_*, St_Ground_*, St_CloudFloor_*, wafer tiles) leave their four sides
out of the mesh so tiles abut without hidden faces; where a side is open to the air (a raised tile with no terrace under
its edge, a tile over a step) Roblox culls the tile's back faces and the side reads as a hole straight through the
ground. compose/seal.py closes those sides with these. A flat soil seal did that too, but read as a plain wall where
the island should show a bank (Meadow_13, pass 7); this one steps like the terraces: one stud out per row (H5 and H8
two rows at the top stay flush with the tile edge), turf on every step, soil, stone and rock under it, in the stage
palette (shared atlas texture, so one mesh serves every island). Heights: 1 (a turf lip), 2, 5, 8; depth (Z) 2, 2, 4,
6, so the pivot sits on the stud grid. Variants W<w>H<h>, widths 4, 8, 16, 32, 64. No kit collision: where a bank
stands on a floor someone walks on, seal.bank_collision gives the stage one wedge (or a ledge box) from the upper floor
down to the step at its foot, so feet follow the steps with no hitch."""
import os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import strata_from_top  # noqa: E402

WIDTHS = (4, 8, 16, 32, 64)
DEPTH = {1: 2, 2: 2, 5: 4, 8: 6}
VARIANTS = {f"W{w}H{h}": {"w": w, "h": h} for w in WIDTHS for h in DEPTH}


def _size(params, tile):
    v = VARIANTS[params.get("variant", "W16H5")]
    return (v["w"], v["h"], DEPTH[v["h"]])


def width_of_row(t: int, H: int, D: int) -> int:
    """Studs of the bank (from the back) in row t counted from the top: 1 in the top row(s), D at the foot."""
    if H <= 1:
        return D
    return int(min(D, 1 + np.floor(t * (D - 1) / (H - 1) + 1e-9)))


META = {
    "name": "T_Seal_Bank", "category": "trim", "tags": ["terrain", "terrace", "seal"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "voxel": 1.0, "size": _size, "texture": "shared", "collision": "none",
    "variants": VARIANTS, "budget": 400,
}


def build(g, ctx):
    W, H, D = g.shape
    for y in range(H):
        t = H - 1 - y
        w = width_of_row(t, H, D)
        g.box(0, y, D - w, W, y + 1, D, "rock")
    g.grass_cap("grass", depth=1, drip=0, under=("rock",), light_chance=0.0, shade_chance=0.0)
    strata_from_top(g, H, [(2, "soil"), (H // 2 + 1, "stone"), (10 ** 4, "rock")], seed=ctx.seed, dither=0.0)
    # the back (on the tile's side plane) shows where the tile is open on its far side too: rows at least 2 deep get a
    # 1-stud checker of 8 by 3 recesses there, so it is no flat panel (flatwall.py) and the bank still closes the side
    # (cut after the paint, so no turf inside a recess)
    y, k = H - 2, 0
    while y > 0:
        y0 = max(0, y - 3)
        if width_of_row(H - 1 - (y - 1), H, D) >= 2:
            for x in range(8 * (k % 2), W, 16):
                g.box(x, y0, D - 1, min(W, x + 8), y, D, None)
        y, k = y0, k + 1
