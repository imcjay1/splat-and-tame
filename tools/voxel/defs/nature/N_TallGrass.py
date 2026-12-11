"""Tall grass clump 5 x 5 studs, up to 7 studs high: A arching blades, B wheat-like seed heads, C broad sword blades. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _grass2 import *  # noqa

META = {
    "name": "N_TallGrass", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (20, 30, 20), "budget": 1000, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    tall_grass(g, ctx.params['variant'])
