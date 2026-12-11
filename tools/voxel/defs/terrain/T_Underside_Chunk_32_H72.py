"""Island underside chunk, 32 x 32 studs, 72 deep (grid top is the underside of the ground tiles; sides open, top closed).
The border wall is 24 studs deep on all four sides for every variant of this depth, so neighbouring chunks of the same
depth meet exactly; shallower chunks beside deeper ones form the stepped massif. The interior is a contoured mound
with stalactites. Rim chunks sit 8 studs inside the lip of T_Ground_Edge_* (its taper ends 8 studs back)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_underside

META = {
    "name": "T_Underside_Chunk_32_H72", "category": "cliff", "tags": ["terrain", "underside"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (64, 2 * 72, 64), "ground_y": None, "closed": ["+y"],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 2500,
}


def build(g, ctx):
    build_underside(g, ctx, 72)
