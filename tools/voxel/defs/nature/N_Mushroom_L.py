"""Mushroom L (8 x 8 x 10 studs): same three caps at 0.5 stud voxels. Anchor = stem base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Mushroom_L", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 20, 16), "budget": 1200, "tier": "S", "voxel": 0.5,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    mushroom(g, ctx.params['variant'])
