"""Tall frosted pine, six tiers with a crystal tip. About 16 x 30 studs. Variants A ice, B lilac. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrostPine_L", "category": "foliage", "tags": ["tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 62, 32), "budget": 3000,
    "variants": {"A": {"role": "leaf"}, "B": {"role": "leaf_alt"}},
}


def build(g, ctx):
    pine(g, 16, 16, 15, 6, ctx.params["role"], y0=8, tier_h=11, step=9, trunk_h=14, tipcrystal=True)
