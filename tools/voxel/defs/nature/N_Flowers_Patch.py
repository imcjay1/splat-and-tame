"""Flower patch: a mat of leaves with 7 to 9 hand-placed small flowers (plus and cup heads), four colourways and layouts. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Flowers_Patch", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 8, 16), "budget": 900, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}},
}


def build(g, ctx):
    patch(g, ctx.params['variant'])
