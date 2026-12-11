"""Big boulder XL, T tier (1 stud voxels): A mossy stack, B twin stones, C shard. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _rocks import *  # noqa

META = {
    "name": "N_Boulder_XL", "category": "rock", "tags": ["rock", "decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (20, 15, 20), "budget": 900, "tier": "T", "voxel": 1.0,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    rock(g, ctx.params["variant"])
