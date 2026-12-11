"""Large cloud, 48 x 24 x 12 studs (1-stud blocks, bevelled). Backdrop decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_L", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "islands": ["meadow", "storm"],
    "size": (96, 24, 48), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 2000,
}


def build(g, ctx):
    n = {"A": 8, "B": 8 + 1, "C": 8 - 1, "D": 8, "E": 8 + 1, "F": 8 - 1}[ctx.params["variant"]]
    build_cloud(g, ctx, n, ctx.params["variant"] in ("A", "D"), q=4)
