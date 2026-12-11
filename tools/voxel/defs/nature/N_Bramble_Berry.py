"""Berry bramble with arching canes (A red berries, B tall with dark berries, C blossom)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Bramble_Berry", "category": "foliage", "tags": ["plant", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (20, 22, 20), "budget": 2500, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    bramble(g, ctx.params["variant"])
