"""Blossom tree L: tiered peach/pink canopy with hanging blossom clumps and white petals. Anchor = trunk base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trees import *  # noqa

META = {
    "name": "N_Tree_Blossom_L", "category": "foliage", "tags": ["tree", "decor", "solid-trunk"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (40, 56, 40), "budget": 3000, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    puff_tree(g, "L", ctx.params["variant"], kind="blossom")
