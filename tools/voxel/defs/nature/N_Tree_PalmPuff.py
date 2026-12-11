"""Palm-ish puff tree: curved trunk, frond crown and coconuts (A straight, B leaning, C twin)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _extras import *  # noqa

META = {
    "name": "N_Tree_PalmPuff", "category": "foliage", "tags": ["tree", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (36, 36, 28), "budget": 3000, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    palm(g, ctx.params["variant"])
