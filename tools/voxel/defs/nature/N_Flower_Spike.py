"""Tall flowers, three forms: A tapering lupin spike, B branched delphinium with side spikes, C allium globe on a bare stem. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers2 import *  # noqa

META = {
    "name": "N_Flower_Spike", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (14, p['h'] + 8, 14), "budget": 350, "tier": "F", "voxel": 0.25,
    "variants": {'A': {'h': 18}, 'B': {'h': 24}, 'C': {'h': 22}},
}


def build(g, ctx):
    R = {'A': ('flower_a', 'flower_a.light'), 'B': ('flower_b', 'flower_b.light'), 'C': ('roof.light', 'trim')}[ctx.params['variant']]
    spike_v(g, ctx.params['variant'], ctx.params['h'], *R)
