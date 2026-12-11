"""Pine M: stacked octagon skirts on a short trunk (A tall, B narrow, C leaning broad)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras import *  # noqa
from _v3 import pine2  # noqa

META = {
    "name": "N_Tree_Pine_M", "category": "foliage", "tags": ["tree", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (22, 36, 22), "budget": 4000, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    pine2(g, "M", ctx.params["variant"])
