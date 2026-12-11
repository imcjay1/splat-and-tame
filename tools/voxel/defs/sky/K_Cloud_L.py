"""Large cloud, 48 x 12 x 24 studs on the 1-stud tier (2-stud blocks, bevelled). Backdrop decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_L", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_b"],
    "voxel": 1.0, "size": (48, 12, 24), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 2000,
}


def build(g, ctx):
    n = {"A": 5, "B": 4, "C": 4, "D": 6, "E": 5, "F": 4}[ctx.params["variant"]]
    build_cloud(g, ctx, n, False, q=2)
