"""Cloud wisp: a loose floating cluster of soft cloud puffs with a darker underside, decor to dot between islands. About
10 x 5 x 6 studs. Variants A, B and C differ in puff count. Anchor = bottom centre (hovers by its own height)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudWisp", "category": "prop", "tags": ["storm", "decor", "cloud"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 12, 16), "budget": 1400,
    "variants": {"A": {"n": 3}, "B": {"n": 4}, "C": {"n": 5}},
}


def build(g, ctx):
    n = ctx.params["n"]; rng = ctx.rng
    for i in range(n):
        x = 5 + i * (14 // max(1, n - 1)); y = 5 + int(rng.integers(0, 3)); s = int(rng.integers(3, 5))
        puff(g, x, y, 8, s + 1, 3, s, "light" if i % 2 else "wisp", ry_down=2, q=1, cut=1)
    puff(g, 12, 4, 8, 9, 2, 5, "dark", ry_down=1, q=1, cut=1)
