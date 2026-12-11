"""Airship mooring crates: a stack of banded wood and metal crates, a barrel and a tarp roll beside a coil of rope, no Neon.
About 12 x 7 x 10 studs. Variants A to C change the stacking. Front is -Z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_MooringCrates", "category": "prop", "tags": ["prop", "storm", "solid", "airship"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 14, 20), "budget": 900,
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    s = ctx.params["s"]
    def crate(x, y, z, w, h, d, role):
        g.chamfer_box(x, y, z, x + w, y + h, z + d, role, corner=0)
        g.box(x, y + h // 2, z, x + w, y + h // 2 + 1, z + d, "metal.shade")
        g.box(x + w // 2, y, z, x + w // 2 + 1, y + h, z + d, "wood.shade")
    crate(1, 0, 2, 9, 6, 8, "wood"); crate(2, 6, 3, 7, 5, 6, "wood.light" if s != 2 else "metal")
    crate(11, 0, 4, 7, 5, 7, "metal" if s == 3 else "wood")
    g.chamfer_box(19, 0, 5, 23, 8, 9, "wood.shade", corner=1)         # barrel
    g.box(19, 3, 5, 23, 4, 9, "metal.light")
    g.chamfer_box(12, 5, 5, 20, 8, 8, "cloth", corner=1) if s == 1 else None
    g.chamfer_box(10, 0, 12, 17, 3, 19, "wood.light", corner=2)       # rope coil
    g.box(12, 1, 14, 15, 3, 17, None) if False else None
