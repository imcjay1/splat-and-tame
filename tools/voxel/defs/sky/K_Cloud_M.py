"""Medium cloud, 24 x 14 x 8 studs (1-stud blocks, bevelled). Backdrop decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_M", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_b"],
    "size": (48, 16, 28), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 1500,
}


def build(g, ctx):
    n = {"A": 2, "B": 2, "C": 3, "D": 2, "E": 2, "F": 3}[ctx.params["variant"]]
    build_cloud(g, ctx, n, False)
