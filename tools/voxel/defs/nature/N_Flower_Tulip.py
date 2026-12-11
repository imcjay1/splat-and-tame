"""Single tulip: stem, two long leaves, a four-point cup (three heights and colourways). Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Flower_Tulip", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": lambda p, t: (10, p['h'] + 6, 10), "budget": 200, "tier": "F", "voxel": 0.25,
    "variants": {"A": {'h': 8}, "B": {'h': 12}, "C": {'h': 16}},
}


def build(g, ctx):
    P = {'A': ('flower_a', 'flower_a.light'), 'B': ('leaf_alt', 'leaf_alt.light'), 'C': ('roof', 'roof.light')}[ctx.params['variant']]
    tulip(g, 5, 5, ctx.params['h'], *P)
