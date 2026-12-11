"""Pond corner: banks on -Z and -X, rounded water corner. Straights (T_Water_Pool_Edge) join at +X and +Z (rotate the edge for the -X bank)."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_water, pool_mask, path_mask

META = {
    "name": "T_Water_Pool_Corner", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "+z"],
    "preview_tile": None, "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    m = pool_mask("corner", g.W, var)
    build_water(g, ctx, m, var)
