"""Hay bale (A lying, B upright, C round), 4 x 3 x 3 studs. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa
from _extras import log_v, hay_v  # noqa

META = {
    "name": "N_HayBale", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (24, 16, 16), "budget": 1200, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    hay_v(g, ctx.params['variant'])
