"""Giant crystal outcrop for set-piece corners: a towering faceted mother crystal with a glowing core, eight satellites and
low stubs. About 40 x 54 x 40 studs. Variants: A ice blue, B lilac. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Crystal_XL", "category": "rock", "tags": ["crystal", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (80, 108, 80), "budget": 6000,
    "variants": {"A": {"roles": ["leaf"] * 5, "n": 7}, "B": {"roles": ["leaf_alt", "leaf", "leaf_alt", "leaf_alt", "leaf"], "n": 7}},
}


def build(g, ctx):
    cluster2(g, 40, 40, 37, 104, ctx.params["n"], ctx.params["roles"], base_h=5, seed=4, core=True, pk=0.48, mw=26, spread=0.24)
