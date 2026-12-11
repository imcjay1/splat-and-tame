"""Large cloud, 48 x 24 x 12 studs (1-stud blocks, bevelled). Backdrop decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_L", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "islands": ["meadow_a", "storm_b"],
    "size": (96, 24, 48), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 2000,
}


def build(g, ctx):
    n = {"A": 5, "B": 4, "C": 4, "D": 6, "E": 5, "F": 4}[ctx.params["variant"]]
    build_cloud(g, ctx, n, False, q=4)
