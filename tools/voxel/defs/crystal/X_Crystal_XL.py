"""Giant crystal outcrop for set-piece corners: a tall mother shard ringed by eight satellites. About 32 x 42 x 32 studs.
Variants: A ice blue, B lilac. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_XL", "category": "rock", "tags": ["crystal", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal"], "size": (64, 84, 64), "budget": 4000,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 8}, "B": {"roles": ["leaf_alt", "leaf", "leaf_alt", "leaf_alt", "leaf"], "n": 8}},
}


def build(g, ctx):
    crystal_cluster(g, 32, 32, 29, 80, ctx.params["n"], ctx.params["roles"], base_h=6, seed=4, glow=True, spread=0.24)
    rubble(g, 32, 32, 29, 8, seed=3, maxh=3)
    rock_skin(g)
