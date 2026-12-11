"""Single bell flower (harebell): arching stem with three hanging bells. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Flower_Bell", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": lambda p, t: (16, p['h'] + 3, 8), "budget": 300, "tier": "F", "voxel": 0.25,
    "variants": {"A": {'h': 10}, "B": {'h': 14}, "C": {'h': 18}},
}


def build(g, ctx):
    R = {'A': 'flower_b', 'B': 'flower_a', 'C': 'leaf_alt'}[ctx.params['variant']]
    bell(g, 4, 4, ctx.params['h'], R)
