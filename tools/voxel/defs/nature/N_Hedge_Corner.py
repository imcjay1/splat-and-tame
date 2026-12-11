"""Hedge corner matching the 6 deep hedge wall (A plain finial, B ball topiary, C cone topiary)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Hedge_Corner", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 18, 16), "budget": 1800, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    hedge_corner(g, ctx.params["variant"])
