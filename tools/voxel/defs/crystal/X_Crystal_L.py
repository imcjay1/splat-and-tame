"""Large hero crystal: a tall faceted mother crystal with a glowing core slit, ringed by splayed satellites. About
24 x 34 x 24 studs. Variants: A ice blue, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_L", "category": "rock", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (48, 68, 48), "budget": 3500,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 5}, "B": {"roles": ["leaf_alt"] * 5, "n": 6}, "C": {"roles": ["leaf", "leaf_alt", "leaf", "leaf_alt", "leaf"], "n": 5}},
}


def build(g, ctx):
    cluster2(g, 24, 24, 22, 64, ctx.params["n"], ctx.params["roles"], base_h=4, seed=3, core=True, pk=0.5, mw=18)
