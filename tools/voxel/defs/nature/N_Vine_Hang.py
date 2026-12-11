"""Hanging vine for rims, free end at the bottom: A straight, B swaying with a flower, C three strands. Attach the top to the rim. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Vine_Hang", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (10, p['h'], 6), "budget": 300, "tier": "S", "voxel": 0.5, "pivot": "top",
    "variants": {"A": {'h': 18}, "B": {'h': 26}, "C": {'h': 22}},
}


def build(g, ctx):
    vine(g, ctx.params['variant'])
