"""Walkable cloud floor tile, 32 x 32 studs: pale cloud top with lighter drifts and faint swirl lines, grey belly. Walkable top at 4 studs, all four sides closed, patterns wrap so a shelf reads as one floor. Variants A to C."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudFloor_32", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable", "cloud"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 9, 64), "budget": 1500, "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"], "preview_tile": (2, 2),
    "variants": {"A": {"bumps": 0, "seed": 1}, "B": {"bumps": 3, "seed": 2}, "C": {"bumps": 5, "seed": 3}},
}


def build(g, ctx):
    cloud_floor(g, ctx, "flat", **{k: v for k, v in ctx.params.items() if k != "variant"})
