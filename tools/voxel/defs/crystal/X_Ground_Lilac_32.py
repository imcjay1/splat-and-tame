"""Lilac-crystal ground tile: lilac and pale stone patches with tiny crystal studs. 32 x 32 studs, walkable top at 4 studs; patterns wrap so tiles abut with no seam. Variants A to C."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_Ground_Lilac_32", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"],
    "size": (64, 9, 64), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"], "preview_tile": (2, 2),
    "budget": 1200, "variants": {"A": {"bumps": 0, "seed": 1}, "B": {"bumps": 2, "seed": 2}, "C": {"bumps": 3, "seed": 3}},
}


def build(g, ctx):
    ground_tile(g, ctx, "lilac", **{k: v for k, v in ctx.params.items() if k != "variant"})
