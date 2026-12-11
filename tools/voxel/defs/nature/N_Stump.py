"""Tree stump with growth rings (A bare, B mossy, C mossy with a sprout), 4 x 4 x 3 studs, 0.25 voxels. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Stump", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 12, 16), "budget": 450, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    stump(g, ctx.params['variant'])
