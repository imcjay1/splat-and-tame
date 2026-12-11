"""Pond centre: all water over a bed; fills the middle of a pond. All sides closed."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_water, pool_mask, path_mask

META = {
    "name": "T_Water_Pool_Centre", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2), "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    m = pool_mask("centre", g.W, var)
    build_water(g, ctx, m, var)
