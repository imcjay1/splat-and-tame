"""Flower cluster: five to seven mixed stems on a leaf mat (A daisies and tulips, B spikes and bells, C all kinds). 6 x 6 studs. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _misc import *  # noqa

META = {
    "name": "N_Flower_Cluster", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (24, 30, 24), "budget": 1500, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    cluster(g, ctx.params['variant'])
