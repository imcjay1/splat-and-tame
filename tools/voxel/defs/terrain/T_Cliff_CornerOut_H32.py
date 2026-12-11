"""Convex corner for the H32 tall cliff, 8 x 8 studs. Faces -Z and -X; straights attach at +X (face -Z) and +Z (turned)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_tall_cliff, PAL4

META = {
    "name": "T_Cliff_CornerOut_H32", "category": "cliff", "tags": ["terrain", "cliff-corner", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (8, 32, 8), "ground_y": 32, "closed": ["+x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 2500,
}


def build(g, ctx):
    build_tall_cliff(g, ctx, "outer", 32)
