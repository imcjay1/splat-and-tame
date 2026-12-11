"""Cloud terrace: three tiers of fluffy cloud stepping up 4 studs, walkable, with a dark underside. About 16 x 16 x 4 studs.
Variants A, B and C. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudTerrace", "category": "tile", "tags": ["tile", "walkable", "cloud", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 14, 32), "budget": 1800, "ground_y": 12,
    "variants": {"A": {"k": 0}, "B": {"k": 1}, "C": {"k": 2}},
}


def build(g, ctx):
    k = ctx.params["k"]; rng = ctx.rng
    for i in range(3):
        y0 = 2 + i * 3
        w_ = 32 - i * (8 if k != 2 else 5)
        d_ = 32 - i * (8 if k != 1 else 4)
        puff(g, 16, y0 + 2, 16, w_ // 2 - 1, 3, d_ // 2 - 1, "light", ry_down=2, q=2, cut=2, flat_top=True)
    puff(g, 16, 2, 16, 14, 2, 14, "dark", ry_down=1, q=2, cut=2)
