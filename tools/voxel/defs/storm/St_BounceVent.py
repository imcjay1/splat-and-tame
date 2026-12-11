"""Bounce vent: a round slate vent with a glowing teal grate that launches creatures upward, steam wisps rising. About
8 x 8 x 3 studs. Variants A idle, B venting hard, C yellow-ringed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_BounceVent", "category": "prop", "tags": ["storm", "decor", "walkable"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 22, 24), "budget": 1500,
    "variants": {"A": {"k": 0}, "B": {"k": 1}, "C": {"k": 2}},
}


def build(g, ctx):
    k = ctx.params["k"]
    plinth(g, 12, 12, 11.5, 11.5, 4, "rock", seed=2, th=2, shrink=0.15)
    g.chamfer_box(3, 4, 3, 21, 6, 21, "stone", corner=4)
    g.chamfer_box(6, 5, 6, 18, 6, 18, "ink", corner=3)
    g.chamfer_box(7, 6, 7, 17, 7, 17, "glow", corner=3)
    for i in range(7, 18, 3):
        g.box(i, 6, 7, i + 1, 7, 17, "metal")
    if k == 2:
        g.chamfer_box(4, 6, 4, 20, 7, 20, "accent", corner=4); g.chamfer_box(7, 6, 7, 17, 7, 17, "glow", corner=3)
    for (x, y, z, s) in ((11, 8, 11, 3), (12, 13, 12, 4), (11, 18, 11, 3))[: (3 if k else 2)]:
        puff(g, x + 1, y, z + 1, s, 2, s, "mist", ry_down=1, q=1, cut=1)
    slate_skin(g, drip=0)
