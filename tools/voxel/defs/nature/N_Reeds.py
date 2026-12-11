"""Reeds: pond-edge stalks with cattail heads (A two heads, B tall with three, C short with one). Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Reeds", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": (12, 18, 12), "budget": 250, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    P = {'A': (12, 2), 'B': (16, 3), 'C': (9, 1)}[ctx.params['variant']]
    reeds(g, 6, 6, *P)
