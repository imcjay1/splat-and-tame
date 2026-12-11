"""Cloud floor cornerin piece, 16 studs: the walkable cloud floor with its free edge(s) rolled into puffy lips and dark wisps hanging below. Free edge faces -Z (corner_out also -X). Rotate in 90 degree steps. Variants A to C."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudFloor_CornerIn_16", "category": "tile", "tags": ["terrain", "ground", "walkable", "cloud"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 9, 32), "budget": 1200, "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "variants": {"A": {"bumps": 0, "seed": 1}, "B": {"bumps": 3, "seed": 2}, "C": {"bumps": 5, "seed": 3}},
}


def build(g, ctx):
    cloud_floor(g, ctx, "corner_in", **{k: v for k, v in ctx.params.items() if k != "variant"})
