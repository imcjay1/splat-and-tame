"""Airship mooring mast: a riveted metal mast on a slate footing with a cross-arm, a ring and a rope coil, a small flag and
a lamp housing in teal (no Neon). About 12 x 28 x 12 studs. Variants A to C change flag colour. Front is -Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_MooringMast", "category": "prop", "tags": ["prop", "storm", "solid", "airship"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 56, 24), "budget": 1800,
    "variants": {"A": {"f": "accent"}, "B": {"f": "accent2"}, "C": {"f": "cloth"}},
}


def build(g, ctx):
    f = ctx.params["f"]
    plinth(g, 12, 12, 11, 11, h=5, role="rock", seed=3)
    pole(g, 12, 12, 5, 48, w=3, role="metal", rings=(12, 22, 32, 42), ring_role="metal.light")
    g.box(3, 40, 11, 21, 42, 14, "metal.light")                       # cross-arm
    g.chamfer_box(9, 46, 9, 15, 52, 15, "metal.shade", corner=1)
    g.box(10, 47, 8, 14, 51, 9, "accent2")                              # lamp lens
    g.box(11, 52, 11, 13, 56, 13, "metal")
    for y in range(4, 14):                                              # rope coil
        g.chamfer_box(14, y, 6, 20, y + 1, 12, "wood" if y % 2 else "wood.light", corner=2)
    for x in range(14, 22): g.box(x, 49, 12, x + 1, 53 - (x - 14) // 3, 13, f)   # flag
