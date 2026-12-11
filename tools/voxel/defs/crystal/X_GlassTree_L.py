"""Large glass tree for the Glass Grove: stocky faceted trunk, four branching glass limbs, each carrying a lobe of faceted
crystals. About 26 x 32 studs. Variants A ice, B lilac. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "X_GlassTree_L", "category": "foliage", "tags": ["exempt-span", "tree", "crystal", "decor", "solid-trunk"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (56, 84, 56), "budget": 4500,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    glass_tree2(g, 28, 28, ctx.params["roles"], trunk_h=28, tw=7, nl=4, limb_h=14, lobe_h=16, reach=11, seed=ord(ctx.name[-1]) + 5, w=6)
