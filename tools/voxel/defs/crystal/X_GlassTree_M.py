"""Medium glass tree: faceted trunk, three branching glass limbs, each carrying a lobe of faceted crystals. About 13 x 21
studs. Variants A ice, B lilac, C mixed. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlassTree_M", "category": "foliage", "tags": ["tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (36, 56, 36), "budget": 2800,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}, "C": {"roles": ["leaf", "leaf"]}},
}


def build(g, ctx):
    glass_tree2(g, 18, 18, ctx.params["roles"], trunk_h=18, tw=4, nl=3, limb_h=9, lobe_h=12, reach=7, seed=ord(ctx.name[-1]), w=4)
