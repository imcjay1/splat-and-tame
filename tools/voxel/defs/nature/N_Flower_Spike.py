"""Tall flower spike (lupin or foxglove): rosette of leaves and a tapering column of florets in bands. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Flower_Spike", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": lambda p, t: (12, p["h"] + 4, 12), "budget": 350, "tier": "F", "voxel": 0.25,
    "variants": {"A": {'h': 16}, "B": {'h': 22}, "C": {'h': 28}},
}


def build(g, ctx):
    R = {'A': ('flower_a', 'flower_a.light'), 'B': ('flower_b', 'flower_b.light'), 'C': ('roof.light', 'trim')}[ctx.params['variant']]
    spike(g, 6, 6, ctx.params['h'], *R)
