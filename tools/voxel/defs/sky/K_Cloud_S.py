"""Small cloud, 12 x 8 x 6 studs: flat-bottomed row of stepped spheres, shaded underneath. Backdrop decor, no collision. Variants A to F change puff count and layout."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_S", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_b"],
    "size": (24, 12, 16), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 600,
}


def build(g, ctx):
    n = {"A": 2, "B": 3, "C": 2, "D": 3, "E": 3, "F": 2}[ctx.params["variant"]]
    build_cloud(g, ctx, n, False)
