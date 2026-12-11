"""Weeping willow: dome crown with long hanging curtains (A even, B open to one side, C alternating long and short)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras import *  # noqa

META = {
    "name": "N_Tree_Willow", "category": "foliage", "tags": ["tree", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (30, 44, 30), "budget": 3500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    willow(g, ctx.params["variant"])
