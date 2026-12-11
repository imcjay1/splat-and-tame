"""Airship gangway: a walkable plank ramp from a metal landing to a mooring platform with side rails, rope rungs and a riveted
frame. About 32 x 7 x 10 studs, rising gently along +X. Variants A to C change rail colour. Front is -Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Gangway", "category": "prop", "tags": ["prop", "storm", "solid", "walkable", "airship"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 24, 20), "budget": 1500,
    "variants": {"A": {"r": "metal"}, "B": {"r": "wood"}, "C": {"r": "accent"}},
}


def build(g, ctx):
    r = ctx.params["r"]
    for x in range(64):
        y = 6 + x // 6
        g.box(x, y, 4, x + 1, y + 2, 16, "wood" if (x // 3) % 2 else "wood.light")
        g.box(x, y - 2, 4, x + 1, y, 6, "metal.shade"); g.box(x, y - 2, 14, x + 1, y, 16, "metal.shade")
        if x % 8 == 0:
            g.box(x, y + 2, 4, x + 1, y + 10, 5, r); g.box(x, y + 2, 15, x + 1, y + 10, 16, r)
        g.box(x, y + 9, 4, x + 1, y + 10, 5, r); g.box(x, y + 9, 15, x + 1, y + 10, 16, r)
    g.box(0, 0, 2, 6, 6, 18, "rock"); g.box(58, 0, 2, 64, 18, 18, "rock")
    g.paint(g.exposed_top() & g.is_("rock"), "stone.light")
