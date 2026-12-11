"""Outer (convex) corner for terrace walls, 4x4 studs, 4 high. Faces -Z and -X. The straight pieces attach at +X and +Z; rotate the straight 90 degrees for the second wall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_cliff

H = 4
META = {
    "name": "T_Terrace_CornerOut", "category": "cliff", "tags": ["terrain", "cliff-corner", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (8, 2 * H, 8), "ground_y": 2 * H, "closed": ["+x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 400,
}


def build(g, ctx):
    build_cliff(g, ctx, "outer", H, META["closed"])
