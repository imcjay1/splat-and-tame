"""Frosted pine: a short bark trunk under four stepped octagonal tiers of ice-blue needles, each capped with frost.
About 10 x 18 studs. Variants A ice, B lilac, C pale frosted grey-blue. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrostPine_M", "category": "foliage", "tags": ["tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (20, 36, 20), "budget": 1500,
    "variants": {"A": {"role": "leaf"}, "B": {"role": "leaf_alt"}, "C": {"role": "stone"}},
}


def build(g, ctx):
    pine(g, 10, 10, 9, 4, ctx.params["role"], y0=5, tier_h=8, step=7, trunk_h=9)
