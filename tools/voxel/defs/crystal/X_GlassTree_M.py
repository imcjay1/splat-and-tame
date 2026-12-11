"""Glass tree: a faceted crystal trunk carrying a canopy of stacked gem blocks, hanging icicles under the canopy and a
few glowing fruit. About 12 x 20 studs. Variants A ice, B lilac, C mixed. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlassTree_M", "category": "foliage", "tags": ["tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal"], "size": (26, 42, 26), "budget": 2000,
    "variants": {"A": {"roles": ["leaf", "leaf"]}, "B": {"roles": ["leaf_alt", "leaf_alt"]}, "C": {"roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    glass_tree(g, 13, 13, ctx.params["roles"], trunk_h=18, cy=27, big=10, small=6)
