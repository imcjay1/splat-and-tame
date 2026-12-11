"""Tall cliff face, H32: one piece, 16 studs long, 8 deep, 32 high, on the 1-stud tier. Grass lip with drips, 4 rock courses (stone, rock, stone ...) each stepped back for ledges, notch and buttress runs, wandering strata, moss streaks, dark plinth foot. Replaces stacked H24 pieces. Face is -Z; both ends carry the same profile, so runs and the corners join."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_tall_cliff, PAL4

META = {
    "name": "T_Cliff_Straight_H32", "category": "cliff", "tags": ["terrain", "cliff", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 32, 8), "ground_y": 32, "closed": ["+x", "-x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 2500,
}


def build(g, ctx):
    build_tall_cliff(g, ctx, "straight", 32)
