"""Low crystal bush: a knot of short faceted buds with frost on the footing, the crystal answer to a hedge or bush.
About 9 x 7 x 9 studs. Variants A ice, B lilac, C mixed. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CrystalBush", "category": "foliage", "tags": ["crystal", "decor"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (18, 16, 18), "budget": 700,
    "variants": {"A": {"roles": ['leaf']}, "B": {"roles": ['leaf_alt']}, "C": {"roles": ['leaf', 'leaf_alt']}},
}


def build(g, ctx):
    r = ctx.params["roles"]
    mound(g, 9, 9, 6, 5, 2, "rock", seed=2, th=1)
    rng = ctx.rng
    spots = [(9, 9, 12), (5, 7, 8), (13, 8, 9), (6, 13, 7), (12, 13, 8), (9, 5, 6), (3, 11, 5), (15, 11, 5)]
    for i, (x, z, h) in enumerate(spots):
        c = ((x - 9) * 0.25, (z - 9) * 0.25)
        shard(g, x, z, 1, 3 if h < 8 else 4, h, lean=c, role=r[i % len(r)], q=1)
    rock_skin(g)
