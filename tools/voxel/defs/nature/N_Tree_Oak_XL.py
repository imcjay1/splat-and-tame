"""N_Tree_Oak_XL: 60 stud milestone oak (Meadow_10), T tier (1 stud voxels). A broad crown, B twin crowns on a forked
trunk, C stacked tiers with a hollow. Anchor = trunk base centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trees import *  # noqa

META = {
    "name": "N_Tree_Oak_XL", "category": "foliage", "tags": ["tree", "landmark-small", "solid-trunk"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy"], "size": (48, 60, 48), "budget": 8000, "tier": "T", "voxel": 1.0, "max_col_boxes": 24,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    oak_xl(g, ctx.params["variant"])
