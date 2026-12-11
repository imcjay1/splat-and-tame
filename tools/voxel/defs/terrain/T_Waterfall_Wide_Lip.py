"""Wide waterfall lip: a +8 terrace bank with a 12-stud channel (matching T_Waterfall_Wide) entering from +Z, spilling over the lip and down the bank steps, foam at the foot. 16 studs long; sits at the top of a wide fall or at a terrace edge."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_waterfall_lip, PAL4

META = {
    "name": "T_Waterfall_Wide_Lip", "category": "cliff", "tags": ["terrain", "water", "waterfall", "terrace", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 8, 8), "ground_y": 8, "closed": ["+x", "-x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 900,
}


def build(g, ctx):
    build_waterfall_lip(g, ctx, 8, 12)
