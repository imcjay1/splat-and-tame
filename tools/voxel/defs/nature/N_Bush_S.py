"""Bush S: A plain three-lobe mound, B flowering (plus-shaped flowers), C berries on a kidney shape. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _plants import *  # noqa

META = {
    "name": "N_Bush_S", "category": "foliage", "tags": ["plant", "decor"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (16, 15, 16), "budget": 450, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    kind = {"A": "plain", "B": "flower", "C": "berry"}[ctx.params["variant"]]
    bush(g, ctx.params["variant"], kind)
