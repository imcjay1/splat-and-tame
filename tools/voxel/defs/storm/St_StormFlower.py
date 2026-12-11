"""Storm flower: a teal stalk with two leaves and a bowl of yellow petals round a glowing heart, the Rain Gardens bloom.
About 8 x 11 studs. Variants A yellow, B pale teal, C three blooms. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_StormFlower", "category": "prop", "tags": ["storm", "decor"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (16, 22, 16), "budget": 1000,
    "variants": {"A": {"roles": ["accent"], "n": 1}, "B": {"roles": ["flower_b"], "n": 1}, "C": {"roles": ["accent", "flower_b"], "n": 3}},
}


def build(g, ctx):
    r = ctx.params["roles"]
    g.box(5, 0, 5, 11, 1, 11, "rock")
    g.box(6, 1, 6, 10, 2, 10, "rock.shade")
    if ctx.params["n"] == 1:
        g.box(7, 1, 7, 9, 10, 9, "leaf.shade")
        g.box(9, 3, 7, 12, 4, 9, "leaf"); g.box(11, 4, 7, 13, 5, 9, "leaf"); g.box(12, 5, 7, 14, 6, 9, "leaf.light")
        g.box(4, 5, 7, 7, 6, 9, "leaf"); g.box(3, 6, 7, 5, 7, 9, "leaf"); g.box(2, 7, 7, 4, 8, 9, "leaf.light")
        bloom_petals(g, 8, 8, 10, r[0], n=6, h=7, ring=2)
        g.box(7, 10, 7, 9, 14, 9, "glow")
    else:
        for (x, z, hh, ro, rr) in ((8, 8, 11, r[0], 3), (3, 11, 5, r[1], 2), (13, 4, 6, r[1], 2)):
            g.box(x - 1, 1, z - 1, x + 1, hh, z + 1, "leaf.shade")
            bloom_petals(g, x, z, hh, ro, n=6, h=6 if hh > 8 else 4, ring=rr)
            g.box(x - 1, hh, z - 1, x + 1, hh + (4 if hh > 8 else 2), z + 1, "glow")
