"""Concave corner for the H32 tall cliff, 16 x 16 studs. Straights attach at +X (face -Z) and -Z (face +X, the straight turned)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_tall_cliff, PAL4

META = {
    "name": "T_Cliff_CornerIn_H32", "category": "cliff", "tags": ["terrain", "cliff-corner", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 32, 16), "ground_y": 32, "closed": ["+x", "-z"],
    "variants": {"A": {}, "B": {}}, "budget": 2500,
}


def build(g, ctx):
    build_tall_cliff(g, ctx, "inner", 32)
