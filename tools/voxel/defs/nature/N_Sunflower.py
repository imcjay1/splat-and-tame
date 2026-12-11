"""Sunflower (0.5 stud voxels): thick stem, two big leaves, a 4.5 stud disc head. A upright 13.5 studs, B nodding 16.5, C with a side bud 19.5. Anchor = stem base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Sunflower", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (12, p['h'], 12), "budget": 800, "tier": "S", "voxel": 0.5,
    "variants": {"A": {'h': 27}, "B": {'h': 33}, "C": {'h': 39}},
}


def build(g, ctx):
    sunflower(g, ctx.params['variant'])
