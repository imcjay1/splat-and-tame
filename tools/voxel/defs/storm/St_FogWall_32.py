"""Tall fog wall backdrop: five stacked rolling bands of pale mist puffs, light at the crown and grey at the foot, to close the
edge of a stage. About 32 wide x 40 high x 8 deep studs. Not walkable. Rotate as needed. Variants A to C."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_FogWall_32", "category": "prop", "tags": ["prop", "storm", "cloud", "backdrop"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 80, 16), "budget": 6500,
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    rng = np.random.default_rng(ctx.params["s"] * 17)
    tones = ("mist", "mist", "light", "light", "light")
    for band in range(5):
        y = 8 + band * 14
        for x in range(3, 64, 12):
            xc = x + int(rng.integers(0, 5))
            puff(g, xc, y, 8, 10, 9, 6, tones[band], ry_down=7, q=2, cut=4)
    puff(g, 32, 4, 8, 30, 6, 7, "mist", ry_down=4, q=2, cut=4)
