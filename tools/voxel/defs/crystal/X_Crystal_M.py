"""Medium crystal cluster with a glowing core slit in the mother crystal. About 12 x 17 x 12 studs. Variants: A ice blue,
B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_M", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (24, 34, 24), "budget": 1800,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 4}, "B": {"roles": ["leaf_alt"] * 5, "n": 4}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 5}},
}


def build(g, ctx):
    cluster2(g, 12, 12, 11, 32, ctx.params["n"], ctx.params["roles"], base_h=3, seed=2, core=True, pk=0.55)
