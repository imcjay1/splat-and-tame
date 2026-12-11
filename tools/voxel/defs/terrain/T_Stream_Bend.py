"""Stream, bend: the channel turns from -Z to +X, stepped round at the outer corner. Rotate in 90 degree steps."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_water, pool_mask, path_mask

META = {
    "name": "T_Stream_Bend", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["-z", "+x"],
    "preview_tile": None, "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    m = path_mask("NE", g.W, "A" if var == "A" else "B", ctx.seed)
    build_water(g, ctx, m, var)
