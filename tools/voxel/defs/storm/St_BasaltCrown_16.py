"""Storm basalt crown, 16 wide (layout/storm5): a cluster of basalt columns standing on a massif top's edge, tallest
in the middle and at the back, so the flat block tops break into a jagged columnar skyline (see _storm_basalt.py).
Face is -Z. No Neon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403
from _storm_basalt import basalt_crown  # noqa: E402

META = {
    "name": "St_BasaltCrown_16", "category": "rock", "tags": ["terrain", "rock"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "voxel": 1.0, "size": (16, 24, 12), "collision": "none",
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    basalt_crown(g, ctx.params["s"])
