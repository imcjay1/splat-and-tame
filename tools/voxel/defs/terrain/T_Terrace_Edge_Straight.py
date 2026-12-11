"""Stepped terrace face between two levels, 16 studs long, 4 deep, 4 high. Face is -Z (the lower level), the upper land is behind (+Z). Grass lip with drips, one rock course per stratum, a plinth foot. Both ends carry the same profile, so runs and corners join without a seam. Rotate in 90 degree steps."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_cliff

H = 4
META = {
    "name": "T_Terrace_Edge_Straight", "category": "cliff", "tags": ["terrain", "cliff", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 2 * H, 8), "ground_y": 2 * H, "closed": ["+x", "-x", "+z"],
    "preview_tile": (3, 1),
    "variants": {"A": {}, "B": {}}, "budget": 500,
}


def build(g, ctx):
    build_cliff(g, ctx, "straight", H, META["closed"])
