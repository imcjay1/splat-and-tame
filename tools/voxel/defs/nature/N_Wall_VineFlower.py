"""Low stone wall wrapped in ivy and blooms (A pink and white blooms, B wisteria curtains, C climbing roses)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Wall_VineFlower", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (20, 14, 6), "budget": 1800, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    vinewall(g, ctx.params["variant"])
