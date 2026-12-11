"""Grass tuft 4 x 4 studs: A upright fan, B arching spray, C with slim seed spikes. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _grass2 import *  # noqa

META = {
    "name": "N_GrassTuft", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (16, 16, 16), "budget": 550, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    tuft_v(g, ctx.params['variant'])
