"""Shard fence run, 16 studs along X: a crystal post at the left end, a stone rail and three picket shards, so runs chain
end to end (pair with X_ShardFence_Post to close a run). Variants A ice, B lilac. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_ShardFence_Run", "category": "fence", "tags": ["fence", "boundary", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 16, 4), "budget": 800,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    r = ctx.params["roles"]
    g.box(0, 0, 0, 4, 2, 4, "rock")
    shard(g, 2, 2, 2, 4, 14, role=r[0], q=1, taper_from=0.6)
    g.box(4, 4, 1, 32, 6, 3, "stone")
    g.paint(g.is_("stone") & (g.Y == 5), "stone.light")
    for x, h, ro in ((9, 8, r[1]), (16, 11, r[0]), (23, 8, r[1])):
        g.box(x - 2, 0, 0, x + 2, 2, 4, "rock")
        shard(g, x, 2, 2, 3, h, role=ro, q=1, lit=False)
    g.grass_cap("grass", depth=1, drip=0, under=("rock", "stone"))
