"""Single daisy: stem with two leaves and a 5 voxel octagon head (cream/yellow, three heights and colourways). Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers import *  # noqa

META = {
    "name": "N_Flower_Daisy", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "candy"], "size": lambda p, t: (10, p['h'] + 4, 10), "budget": 200, "tier": "F", "voxel": 0.25,
    "variants": {"A": {'h': 10}, "B": {'h': 15}, "C": {'h': 20}},
}


def build(g, ctx):
    P = {'A': ('flower_b', 'leaf_alt'), 'B': ('trim', 'flower_a'), 'C': ('leaf_alt.light', 'bark')}[ctx.params['variant']]
    daisy(g, 5, 5, ctx.params['h'], *P)
