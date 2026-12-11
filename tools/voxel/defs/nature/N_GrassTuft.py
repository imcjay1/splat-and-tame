"""Grass tuft: spiky blades with leaning tips; A five blades, B seven blades tall, C low wide with seed heads. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_GrassTuft", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"], "size": (10, 11, 10), "budget": 200, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    P = {'A': dict(n=5, hmax=7), 'B': dict(n=7, hmax=9), 'C': dict(n=7, hmax=5)}[ctx.params['variant']]
    tuft(g, 5, 5, **P)
    if ctx.params['variant'] == 'C':
        for x, z, y in ((5, 5, 5), (4, 6, 4), (6, 4, 4)):
            g.set(x, y, z, 'leaf_alt'); g.set(x, y + 1, z, 'leaf_alt.light')
