"""Mushroom S (4 x 4 x 5 studs, 0.25 voxels): A red dome with cream spots, B orange parasol with two toadlets, C brown puff. Anchor = stem base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Mushroom_S", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 20, 16), "budget": 500, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    mushroom(g, ctx.params['variant'])
