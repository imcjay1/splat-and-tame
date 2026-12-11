"""Giant sunflower set-piece for Sunflower Rows, 30 studs tall (A upright, B nodding, C twin heads). T tier."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _v3 import *  # noqa

META = {
    "name": "N_Sunflower_Giant", "category": "foliage", "tags": ["plant", "landmark-small", "solid"], "island": "any",
    "islands": ["meadow_a", "meadow_e", "meadow", "meadow_d", "candy"], "size": (24, 30, 24), "budget": 5000, "tier": "T", "voxel": 1.0,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    sunflower_giant(g, ctx.params["variant"])
