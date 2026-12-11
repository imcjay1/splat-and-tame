"""Lily pad cluster with lotus flowers and a bud (A, B, C big central pad)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_LilyPad_Cluster", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (32, 8, 32), "budget": 1500, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    lilies(g, ctx.params["variant"])
