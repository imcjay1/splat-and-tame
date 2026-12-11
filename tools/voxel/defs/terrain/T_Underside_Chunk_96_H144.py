"""Island underside chunk, 96 x 96 studs, 144 deep, 1-stud tier, top closed. The wall is 48 deep on all four borders for every variant of this depth, so equal-depth chunks meet exactly; interior is a stepped, contoured mound with stalactites. Rim chunks sit 8 studs inside the lip of T_Ground_Edge_*."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_underside_big, PAL4

META = {
    "name": "T_Underside_Chunk_96_H144", "category": "cliff", "tags": ["terrain", "underside"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (96, 144, 96), "ground_y": None, "closed": ["+y"],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 5500,
}


def build(g, ctx):
    build_underside_big(g, ctx, 96, 144)
