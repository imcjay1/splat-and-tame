"""Closing post for a shard-fence run: a single tall crystal on a stone footing. Variants A ice, B lilac.
About 2 x 8 x 2 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_ShardFence_Post", "category": "fence", "tags": ["fence", "boundary", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (6, 18, 6), "budget": 500,
    "variants": {"A": {"role": "leaf"}, "B": {"role": "leaf_alt"}},
}


def build(g, ctx):
    g.chamfer_box(0, 0, 0, 6, 2, 6, "rock", corner=1)
    shard(g, 3, 3, 2, 4, 16, role=ctx.params["role"], q=1, taper_from=0.6)
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
