"""Slate spire: leaning slabs of banded slate stacked into a jagged tower with storm-moss at the foot and a cracked,
glinting top. About 12 x 35 studs. Variants A single, B split twin, C broken crown. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_SlateSpire", "category": "rock", "tags": ["rock", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 72, 24), "budget": 2500,
    "variants": {"A": {"kind": "single"}, "B": {"kind": "twin"}, "C": {"kind": "broken"}},
}


def slab_stack(g, cx, cz, y0, widths, hs, drift, role="rock"):
    y = y0
    x = cx
    for w_, h_, d in zip(widths, hs, drift):
        x += d
        g.chamfer_box(x - w_ // 2, y, cz - w_ // 2 + 1, x - w_ // 2 + w_, y + h_, cz - w_ // 2 + w_ - 1, role, corner=max(1, w_ // 4))
        y += h_
    return y, x


def build(g, ctx):
    k = ctx.params["kind"]
    plinth(g, 12, 12, 8.5, 8.5, 4, "rock", seed=1)
    if k == "single":
        slab_stack(g, 12, 12, 3, [14, 12, 11, 9, 8, 6, 5, 3], [9, 9, 8, 8, 8, 7, 7, 8], [0, 1, -1, 1, 0, -1, 1, 0])
    elif k == "twin":
        slab_stack(g, 7, 12, 3, [10, 9, 8, 6, 5, 3], [9, 9, 9, 9, 9, 10], [0, -1, 0, 1, -1, 0])
        slab_stack(g, 17, 12, 3, [10, 8, 7, 5, 3], [9, 10, 9, 9, 9], [0, 1, 0, -1, 1])
    else:
        y, x = slab_stack(g, 12, 12, 3, [16, 13, 12, 10, 9], [9, 9, 8, 8, 6], [0, 1, 0, -1, 1])
        slab_stack(g, x + 3, 12, y, [4, 3], [8, 7], [0, 1])
        g.box(x - 5, y - 2, 8, x - 2, y + 1, 14, "rock")
    slate_skin(g, drip=2)
    top = int(np.max(np.where(g.solid)[1]))
    g.set(11, top, 12, "glow")
