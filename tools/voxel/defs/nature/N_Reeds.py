"""Reeds in three shapes: A cattails with brown heads, B papyrus with umbrella tops, C sedge, a low arching fountain with seed plumes. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _grass2 import *  # noqa

META = {
    "name": "N_Reeds", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (14, 24, 14), "budget": 650, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    reeds_v(g, ctx.params['variant'])
