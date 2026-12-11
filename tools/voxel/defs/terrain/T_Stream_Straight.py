"""Stream, straight: an 8-stud-wide channel along Z through a ground tile, with sand shelves and a bed, translucent water."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_water, pool_mask, path_mask

META = {
    "name": "T_Stream_Straight", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["-z", "+z"],
    "preview_tile": (1, 3), "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    m = path_mask("NS", g.W, "A" if var == "A" else "B", ctx.seed)
    build_water(g, ctx, m, var)
