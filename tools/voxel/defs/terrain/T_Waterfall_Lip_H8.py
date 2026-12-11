"""Waterfall lip for a +8 terrace edge: the stepped bank with an 8-stud channel (the width of T_Stream_Straight) that enters from +Z, spills over the lip and runs down the steps as a water sheet with foam at the foot. 16 studs long; joins the Terrace8 edge either side. Water is a Glass part."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_waterfall_lip, PAL4

META = {
    "name": "T_Waterfall_Lip_H8", "category": "cliff", "tags": ["terrain", "water", "waterfall", "terrace", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 8, 8), "ground_y": 8, "closed": ["+x", "-x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 900,
}


def build(g, ctx):
    build_waterfall_lip(g, ctx, 8)
