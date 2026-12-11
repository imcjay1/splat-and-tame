"""Hay bale (A lying, B upright, C round), 4 x 3 x 3 studs. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_HayBale", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "candy"], "size": (16, 12, 12), "budget": 300, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    hay(g, ctx.params['variant'])
