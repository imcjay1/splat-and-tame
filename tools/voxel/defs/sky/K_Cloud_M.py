"""Medium cloud, 24 x 14 x 8 studs (1-stud blocks, bevelled). Backdrop decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_cloud

META = {
    "name": "K_Cloud_M", "category": "prop", "tags": ["sky", "cloud", "decor"],
    "island": "any", "islands": ["meadow", "storm"],
    "size": (48, 16, 28), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 1200,
}


def build(g, ctx):
    n = {"A": 5, "B": 5 + 1, "C": 5 - 1, "D": 5, "E": 5 + 1, "F": 5 - 1}[ctx.params["variant"]]
    build_cloud(g, ctx, n, ctx.params["variant"] in ("A", "D"))
