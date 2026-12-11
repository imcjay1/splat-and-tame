"""Small crystal cluster: frosted rock footing and four faceted shards leaning outward. About 8 x 11 x 8 studs.
Variants: A ice blue, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_S", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal"], "size": (16, 22, 16), "budget": 900,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 4}, "B": {"roles": ["leaf_alt"] * 5, "n": 5}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 4}},
}


def build(g, ctx):
    crystal_cluster(g, 8, 8, 7.5, 19, ctx.params["n"], ctx.params["roles"], base_h=3, seed=1)
