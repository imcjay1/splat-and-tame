"""Hedge wall, 8 studs long (A scalloped top, B battlements with berries, C topiary ball). Ends open so runs join. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Hedge_Wall_8", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 10, 6), "budget": 450, "tier": "S", "voxel": 0.5,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    hedge(g, ctx.params['variant'])
