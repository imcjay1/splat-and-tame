"""Fern: six or seven arching fronds with leaflets. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Fern", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": (12, 8, 12), "budget": 450, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    fern(g, ctx.params['variant'])
