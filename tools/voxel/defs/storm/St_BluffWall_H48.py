"""Storm bluff wall, 16 studs long, 6 deep, 48 high: the outer-bluff version of St_CliffWall_H48 (columnar slate in
alternate pale and dark columns, one mossy ledge, a pale cap with moss on the lip; no block joints or streaks), for the
island's outer bluffs and the massif's inner walls, which are seen from far off. Face is -Z, the land is behind (+Z).
Both ends carry the same profile. Rotate in 90 degree steps. No Neon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403
from _storm_cliff import storm_cliff  # noqa: E402

META = {
    "name": "St_BluffWall_H48", "category": "cliff", "tags": ["terrain", "cliff", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 96, 12), "budget": 800, "ground_y": 96, "closed": ["+x", "-x", "+z"], "preview_tile": (3, 1),
    "variants": {"A": {"s": 1}, "B": {"s": 2}},
}


def build(g, ctx):
    storm_cliff(g, 96, ctx.params["s"], lite=True)
