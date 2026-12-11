"""Storm cliff wall, 16 studs long, 6 deep, 48 high: columnar slate in stacked blocks, alternate pale and dark columns, mossy ledges, wet streaks, a rubble plinth and a pale cap with moss on the lip (see _storm_cliff.py). Face is -Z (the lower level), the upper land is behind (+Z). Both ends carry the same profile, so runs join without a seam. Rotate in 90 degree steps. No Neon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403
from _storm_cliff import storm_cliff  # noqa: E402

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_CliffWall_H48", "category": "cliff", "tags": ["exempt-span", "terrain", "cliff", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 96, 12), "budget": 2200, "ground_y": 96, "closed": ["+x", "-x", "+z"], "preview_tile": (3, 1),
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    storm_cliff(g, 96, ctx.params["s"])
