"""Crystal lamp post: a slate post on a stone foot, a metal lantern frame and a glowing gem lantern with crystal prongs.
About 4 x 14 x 4 studs. Variants A ice, B lilac, C double lamp on a cross-arm. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CrystalLamp", "category": "prop", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (16, 32, 8), "budget": 700,
    "variants": {"A": {"role": "leaf", "n": 1}, "B": {"role": "leaf_alt", "n": 1}, "C": {"role": "leaf", "n": 2}},
}


def lantern(g, cx, y, role):
    g.box(cx - 2, y, 2, cx + 2, y + 1, 6, "metal")
    g.box(cx - 2, y + 1, 2, cx + 2, y + 6, 6, "glow")
    for dx, dz in ((-2, 2), (1, 2), (-2, 5), (1, 5)):
        g.box(cx + dx, y + 1, dz, cx + dx + 1, y + 6, dz + 1, "metal")
    g.box(cx - 3, y + 6, 1, cx + 3, y + 7, 7, "metal")
    shard(g, cx, 4, y + 7, 3, 6, role=role, q=1, lit=False, tip="trim")


def build(g, ctx):
    role = ctx.params["role"]
    g.chamfer_box(5, 0, 1, 11, 2, 7, "rock", corner=1)
    if ctx.params["n"] == 1:
        g.box(7, 2, 3, 9, 20, 5, "bark")
        g.box(6, 2, 2, 10, 4, 6, "stone")
        lantern(g, 8, 20, role)
    else:
        g.chamfer_box(3, 0, 1, 13, 2, 7, "rock", corner=1)
        g.box(7, 2, 3, 9, 16, 5, "bark")
        g.box(2, 16, 3, 14, 18, 5, "bark")
        lantern(g, 3, 18, role)
        lantern(g, 13, 18, "leaf_alt")
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
