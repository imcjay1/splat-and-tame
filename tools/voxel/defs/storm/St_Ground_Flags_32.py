"""Slate flagstone ground tile: offset flags in lawn tones with seams. 32 x 32 studs, walkable top at 4 studs; patterns wrap so tiles abut with no seam. Variants A to C."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Ground_Flags_32", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "size": (64, 9, 64), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"], "preview_tile": (2, 2),
    "budget": 1200, "variants": {"A": {"bumps": 0, "seed": 1}, "B": {"bumps": 2, "seed": 2}, "C": {"bumps": 3, "seed": 3}},
}


def build(g, ctx):
    storm_ground_tile(g, ctx, "flags", **{k: v for k, v in ctx.params.items() if k != "variant"})
