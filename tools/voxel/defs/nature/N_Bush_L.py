"""Bush L: A plain three-lobe mound, B flowering (plus-shaped flowers), C berries on a kidney shape. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _plants import *  # noqa

META = {
    "name": "N_Bush_L", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (28, 26, 28), "budget": 1200, "tier": "S", "voxel": 0.5,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    kind = {"A": "plain", "B": "flower", "C": "berry"}[ctx.params["variant"]]
    bush(g, ctx.params["variant"], kind)
