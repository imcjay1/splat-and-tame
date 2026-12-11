"""Single bell flower, three forms: A arching stem with three bells, B upright stalk with alternating bells, C one big nodding bell over a leaf rosette. Anchor = stem base."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _flowers2 import *  # noqa

META = {
    "name": "N_Flower_Bell", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": lambda p, t: (16, p['h'] + 3, 14), "budget": 350, "tier": "F", "voxel": 0.25,
    "variants": {'A': {'h': 12}, 'B': {'h': 22}, 'C': {'h': 14}},
}


def build(g, ctx):
    R = {'A': 'flower_b', 'B': 'flower_a', 'C': 'leaf_alt'}[ctx.params['variant']]
    bell_v(g, ctx.params['variant'], ctx.params['h'], R)
