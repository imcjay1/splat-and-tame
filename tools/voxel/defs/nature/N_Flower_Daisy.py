"""Single daisy, three distinct forms: A classic octagon disc, B eight-petal star with strap leaves, C nodding disc on a bowed stem with broad leaves. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers2 import *  # noqa

META = {
    "name": "N_Flower_Daisy", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (14, p['h'] + 4, 14), "budget": 350, "tier": "F", "voxel": 0.25,
    "variants": {'A': {'h': 12}, 'B': {'h': 18}, 'C': {'h': 15}},
}


def build(g, ctx):
    P = {'A': ('flower_b', 'leaf_alt'), 'B': ('trim', 'flower_a'), 'C': ('leaf_alt.light', 'bark')}[ctx.params['variant']]
    daisy_v(g, ctx.params['variant'], ctx.params['h'], *P)
