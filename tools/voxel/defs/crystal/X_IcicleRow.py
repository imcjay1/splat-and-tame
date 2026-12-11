"""Icicle row: a frosted stone lip with a fringe of hanging icicles, for terrace edges and cave mouths. Front is -Z.
About 16 x 8 x 4 studs (the lip is at the top; the pivot is the bottom of the longest icicles).
Variants A long blue, B dense lilac, C mixed with a glow drip. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_IcicleRow", "category": "prop", "tags": ["crystal", "decor"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 18, 8), "budget": 1500,
    "variants": {"A": {"gap": 5, "lmin": 6, "lmax": 13, "roles": ["leaf"]}, "B": {"gap": 3, "lmin": 3, "lmax": 8, "roles": ["leaf_alt"]},
                 "C": {"gap": 4, "lmin": 4, "lmax": 11, "roles": ["leaf", "leaf_alt"]}},
}


def build(g, ctx):
    p = ctx.params
    g.chamfer_box(0, 15, 0, 32, 18, 8, "stone", corner=1)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    g.paint(g.solid & (g.Y == 15), "stone.shade")
    g.paint(g.exposed_top(), "grass")
    g.speckle(g.is_("grass"), "grass.light", 0.3, seed=2)
    rng = ctx.rng
    i = 0
    for x in range(2, 31, p["gap"]):
        for z, off in ((2, 0), (5, 2)):
            xx = x + off * (1 if p["gap"] > 3 else 0)
            if xx > 30:
                continue
            h = int(rng.integers(p["lmin"], p["lmax"] + 1)) - (2 if z == 5 else 0)
            icicle(g, xx, z, 14, 3 if h > 5 else 2, h, role=p["roles"][i % len(p["roles"])])
            i += 1
    if p["roles"] == ["leaf", "leaf_alt"]:
        g.set(16, 4, 2, "glow")
        g.set(16, 3, 2, "glow")
