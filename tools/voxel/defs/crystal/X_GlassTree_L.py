"""Large glass tree for the Glass Grove: thick faceted trunk, a crown of five gem blocks and a fringe of icicles.
About 20 x 32 studs. Variants A ice, B lilac. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlassTree_L", "category": "foliage", "tags": ["tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal"], "size": (42, 66, 42), "budget": 3000,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    glass_tree(g, 21, 21, ctx.params["roles"], trunk_h=28, cy=42, big=16, small=9, tw=6)
