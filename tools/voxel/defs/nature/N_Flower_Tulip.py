"""Single tulip, three forms: A closed four-point cup, B open goblet with golden centre, C double bow of two small cups. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers2 import *  # noqa

META = {
    "name": "N_Flower_Tulip", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (14, p['h'] + 7, 14), "budget": 350, "tier": "F", "voxel": 0.25,
    "variants": {'A': {'h': 10}, 'B': {'h': 12}, 'C': {'h': 14}},
}


def build(g, ctx):
    P = {'A': ('flower_a', 'flower_a.light'), 'B': ('leaf_alt', 'leaf_alt.light'), 'C': ('roof', 'roof.light')}[ctx.params['variant']]
    tulip_v(g, ctx.params['variant'], ctx.params['h'], *P)
