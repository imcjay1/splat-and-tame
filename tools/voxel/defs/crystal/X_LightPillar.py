"""Light pillar: a stone and crystal column with glowing slits, a gem at its head and a thin Neon beam rising from it.
About 8 x 28 studs. Variants A ice, B lilac, C twin pillars. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_LightPillar", "category": "prop", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (16, 56, 16), "budget": 1500,
    "variants": {"A": {"role": "leaf", "n": 1}, "B": {"role": "leaf_alt", "n": 1}, "C": {"role": "leaf", "n": 2}},
}


def column(g, cx, cz, h, role, wd=3):
    light, mid, shade = ramp(role)
    g.chamfer_box(cx - 6, 0, cz - 6, cx + 6, 2, cz + 6, "rock", corner=3)
    g.chamfer_box(cx - 5, 2, cz - 5, cx + 5, 4, cz + 5, "stone", corner=2)
    g.chamfer_box(cx - wd, 4, cz - wd, cx + wd, h, cz + wd, mid, corner=1)
    for y in range(6, h - 4, 8):
        g.box(cx - 1, y, cz - wd, cx + 1, y + 5, cz - wd + 1, "glow")
        g.box(cx + wd - 1, y + 3, cz - 1, cx + wd, y + 8, cz + 1, "glow")
    g.box(cx - wd - 1, h, cz - wd - 1, cx + wd + 1, h + 2, cz + wd + 1, "stone.light")
    diamond(g, cx, h + 8, cz, 4, 6, 4, role, tip=None, ry_down=5, q=1)
    g.box(cx - 1, h + 12, cz - 1, cx + 1, h + 24, cz + 1, "glow")
    g.box(cx - 1, h + 24, cz - 1, cx + 1, h + 25, cz + 1, "trim")


def build(g, ctx):
    role = ctx.params["role"]
    if ctx.params["n"] == 1:
        column(g, 8, 8, 24, role)
    else:
        column(g, 4, 8, 18, role, wd=2)
        column(g, 12, 8, 24, "leaf_alt", wd=2)
