"""Giant mushroom XL (T tier, 1 stud voxels, 20 x 20 x 28 studs) for the bounce cap. Anchor = stem base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Mushroom_XL", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (20, 28, 20), "budget": 2500, "tier": "T", "voxel": 1.0,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    mushroom(g, ctx.params['variant'])
