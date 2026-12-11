"""Blossom tree M: tiered peach/pink canopy with hanging blossom clumps and white petals. Anchor = trunk base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trees import *  # noqa

META = {
    "name": "N_Tree_Blossom_M", "category": "foliage", "tags": ["tree", "decor", "solid-trunk"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (26, 36, 26), "budget": 1800, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    puff_tree(g, "M", ctx.params["variant"], kind="blossom")
