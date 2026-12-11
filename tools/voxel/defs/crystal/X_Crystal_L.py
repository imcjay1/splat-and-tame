"""Large crystal cluster with a glowing vein down the main shard. About 20 x 28 x 20 studs.
Variants: A ice blue, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_L", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal"], "size": (40, 56, 40), "budget": 3000,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 5}, "B": {"roles": ["leaf_alt"] * 5, "n": 6}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 5}},
}


def build(g, ctx):
    crystal_cluster(g, 20, 20, 18, 52, ctx.params["n"], ctx.params["roles"], base_h=5, seed=3, glow=True)
    rubble(g, 20, 20, 18, 6, seed=2)
    rock_skin(g)
