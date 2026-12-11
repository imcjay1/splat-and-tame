"""Bare dead tree for Thunderhead: A candelabra, B leaning gnarled, C lightning-split."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras import *  # noqa

META = {
    "name": "N_Tree_Dead", "category": "foliage", "tags": ["tree", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "storm"], "size": (30, 44, 24), "budget": 2500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    dead_tree(g, ctx.params["variant"])
