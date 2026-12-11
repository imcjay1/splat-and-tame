"""Inner (concave) corner for cliff walls, 16x16 studs, 24 high: the two wall bands and the plateau corner they enclose. Straights attach at +X (face -Z) and -Z (face +X, the straight rotated)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_cliff

H = 24
META = {
    "name": "T_Cliff_CornerIn_H24", "category": "cliff", "tags": ["terrain", "cliff-corner", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 2 * H, 32), "ground_y": 2 * H, "closed": ["+x", "-z"],
    "variants": {"A": {}, "B": {}}, "budget": 1000,
}


def build(g, ctx):
    build_cliff(g, ctx, "inner", H, META["closed"])
