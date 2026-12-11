"""Fallen log, 10 studs long, 3 studs thick (A mossy, B broken end, C short). Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa
from _extras import log_v, hay_v  # noqa

META = {
    "name": "N_Log", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (22, 14, 10), "budget": 1200, "tier": "S", "voxel": 0.5,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    log_v(g, ctx.params['variant'])
