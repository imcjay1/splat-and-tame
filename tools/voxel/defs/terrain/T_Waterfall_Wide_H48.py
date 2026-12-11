"""Wide waterfall, H48: 16 studs wide, 8 deep, 48 high, 1-stud tier. A 12-stud water sheet on rock ledges (6 kick-outs), foam-edged plunge pool at the foot, rock cheeks with moss; reads clearly from a distance where the 8-stud T_Waterfall_8x32 reads as a line. Falls toward -Z. Water is a Glass part."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_waterfall_wide, PAL4

META = {
    "name": "T_Waterfall_Wide_H48", "category": "cliff", "tags": ["terrain", "water", "waterfall"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 48, 8), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}}, "budget": 1500,
}


def build(g, ctx):
    build_waterfall_wide(g, ctx, 48)
