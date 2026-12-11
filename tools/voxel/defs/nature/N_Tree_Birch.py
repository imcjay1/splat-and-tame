"""Birch: white trunk with dark marks and airy separate canopy puffs (A, B tall, C leaning)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras import *  # noqa

META = {
    "name": "N_Tree_Birch", "category": "foliage", "tags": ["tree", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (28, 46, 24), "budget": 2500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    birch(g, ctx.params["variant"])
