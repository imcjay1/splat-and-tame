"""N_Tree_Puff_S: puff tree, size S. Short thick trunk, stepped canopy tiers, variants A/B/C differ in
tier layout, lean, roots and stubs. Anchor = trunk base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trees import *  # noqa

META = {
    "name": "N_Tree_Puff_S", "category": "foliage", "tags": ["tree", "decor", "solid-trunk"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (16, 24, 16), "budget": 900, "tier": "S",
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    puff_tree(g, "S", ctx.params["variant"], kind="puff")
