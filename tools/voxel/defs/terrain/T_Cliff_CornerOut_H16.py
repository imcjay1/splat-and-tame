"""Outer (convex) corner for cliff walls, 6x6 studs, 16 high. Faces -Z and -X. The straight pieces attach at +X and +Z; rotate the straight 90 degrees for the second wall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_cliff

H = 16
META = {
    "name": "T_Cliff_CornerOut_H16", "category": "cliff", "tags": ["terrain", "cliff-corner", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (12, 2 * H, 12), "ground_y": 2 * H, "closed": ["+x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 1000,
}


def build(g, ctx):
    build_cliff(g, ctx, "outer", H, META["closed"])
