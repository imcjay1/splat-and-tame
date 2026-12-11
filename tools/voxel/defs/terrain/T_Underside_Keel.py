"""Deep centre keel: a 56-stud top that sits under the deepest underside chunks, narrowing in 8-stud steps to a point 110 studs down, ringed by satellite stalactites. 64 x 112 x 64 studs, top closed. A, B, C vary the taper and crowding."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_keel, PAL4

META = {
    "name": "T_Underside_Keel", "category": "cliff", "tags": ["terrain", "underside", "keel", "floating"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (64, 112, 64), "ground_y": None, "closed": ["+y"],
    "variants": {"A": {}, "B": {}, "C": {}}, "budget": 4000,
}


def build(g, ctx):
    build_keel(g, ctx)
