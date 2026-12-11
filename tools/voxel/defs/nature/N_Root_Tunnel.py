"""Root tunnel to walk through, 11 studs wide inside and 15 tall (A straight, B bending, C with a skylight and splayed foot roots). T tier."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _v3 import *  # noqa

META = {
    "name": "N_Root_Tunnel", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow_a", "meadow_e", "meadow", "meadow_d", "candy"], "size": (24, 16, 32), "budget": 7000, "tier": "T", "voxel": 1.0,
    "max_col_boxes": 24,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    root_tunnel(g, ctx.params["variant"])
