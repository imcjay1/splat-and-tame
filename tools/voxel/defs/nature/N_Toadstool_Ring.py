"""Fairy ring of toadstools on trampled grass (A red, B pale and red, C purple and pink with a giant)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Toadstool_Ring", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (32, 10, 32), "budget": 1800, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    ring(g, ctx.params["variant"])
