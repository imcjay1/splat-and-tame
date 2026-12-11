"""Rounded hedge end cap (A plain finial, B ball topiary, C cone topiary)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras2 import *  # noqa

META = {
    "name": "N_Hedge_End", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (12, 16, 6), "budget": 1200, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    hedge_end(g, ctx.params["variant"])
