"""Fern with full arching fronds: A radial rosette, B steep vase, C spreading with two curled fiddleheads. 4 x 4 studs. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _grass2 import *  # noqa

META = {
    "name": "N_Fern", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (20, 16, 20), "budget": 1800, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    fern_v(g, ctx.params['variant'])
