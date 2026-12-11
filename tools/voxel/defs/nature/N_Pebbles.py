"""Pebble scatter (A loose, B pile, C trail with grass)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Pebbles", "category": "rock", "tags": ["rock", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (24, 4, 24), "budget": 900, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    pebbles(g, ctx.params["variant"])
