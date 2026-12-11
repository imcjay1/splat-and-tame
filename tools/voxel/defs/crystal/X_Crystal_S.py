"""Small crystal cluster: a tiny frosted footing and a fan of faceted crystals with angled tips. About 8 x 11 x 8 studs.
Variants: A ice blue, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_S", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (16, 22, 16), "budget": 900,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 3}, "B": {"roles": ["leaf_alt"] * 5, "n": 4}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 3}},
}


def build(g, ctx):
    cluster2(g, 8, 8, 7.5, 20, ctx.params["n"], ctx.params["roles"], base_h=2, seed=1, pk=0.5, mw=6)
