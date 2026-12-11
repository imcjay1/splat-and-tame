"""Pond edge: 16 x 16 x 4 studs, bank on the -Z side (grass lip, two sand shelves, bed), water filling to 2.5 studs as a separate translucent Glass part. Tiles along X; rotate for the other sides. Lay next to T_Ground_Flat."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_water, pool_mask, path_mask

META = {
    "name": "T_Water_Pool_Edge", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "-x"],
    "preview_tile": (3, 1), "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    var = ctx.params.get("variant", "A")
    m = pool_mask("edge", g.W, var)
    build_water(g, ctx, m, var)
