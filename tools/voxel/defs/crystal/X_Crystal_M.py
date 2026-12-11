"""Medium crystal cluster: tall central shard, five satellites, rubble at the foot. About 12 x 17 x 12 studs.
Variants: A ice blue, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_M", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal"], "size": (24, 34, 24), "budget": 1400,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 6}, "B": {"roles": ["leaf_alt"] * 5, "n": 5}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 5}},
}


def build(g, ctx):
    crystal_cluster(g, 12, 12, 11, 30, ctx.params["n"], ctx.params["roles"], base_h=4, seed=2)
    rubble(g, 12, 12, 11, 4, seed=1)
    rock_skin(g)
