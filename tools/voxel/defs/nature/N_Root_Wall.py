"""Root wall for Puff Tree Roots: a bundle of roots lashed together (A tall ragged, B low with an arched window, C leaning with a knothole). T tier."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _v3 import *  # noqa

META = {
    "name": "N_Root_Wall", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow_a", "meadow_e", "meadow", "meadow_d", "candy"], "size": (32, 22, 10), "budget": 5000, "tier": "T", "voxel": 1.0,
    "max_col_boxes": 24,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    root_wall(g, ctx.params["variant"])
