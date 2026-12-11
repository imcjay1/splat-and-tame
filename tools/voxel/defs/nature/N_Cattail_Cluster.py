"""Cattail cluster with brown heads and arching blades (A, B leaning, C dense)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Cattail_Cluster", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (24, 32, 24), "budget": 1500, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    cattail(g, ctx.params["variant"])
