"""Storm basalt cliff, 16 wide, 48 high (layout/storm5): Thunderhead's stage and massif walls on the rock-cliff contract
(face plane 8 behind the front, rock 12 back). Basalt columns set back in bays and buttresses, broken tops, a sealed
dark-lined cavity so a clipping camera sees a solid dark face (see _storm_basalt.py). Face is -Z. No Neon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403
from _storm_basalt import basalt_cliff  # noqa: E402

META = {
    "name": "St_BasaltCliff_16_H48", "category": "cliff", "tags": ["terrain", "cliff", "exterior"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "voxel": 1.0, "size": (16, 48, 20), "closed": ["+z"], "collision": "none",
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    basalt_cliff(g, ctx.params["s"])
