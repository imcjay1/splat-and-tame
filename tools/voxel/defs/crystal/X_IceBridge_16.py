"""Ice bridge: a 16-stud frosted deck with a pale keel, shard-post rails and a drip of icicles underneath. Walk along X.
8 studs wide, deck surface at 3.5 studs. Variants A ice, B lilac with glowing lamp posts. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_IceBridge_16", "category": "prop", "tags": ["crystal", "bridge", "walkable", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 18, 16), "ground_y": 7, "budget": 1500,
    "variants": {"A": {"role": "leaf", "lamps": False}, "B": {"role": "leaf_alt", "lamps": True}},
}


def build(g, ctx):
    W, H, D = g.shape
    role, lamps = ctx.params["role"], ctx.params["lamps"]
    light, mid, shade = ramp(role)
    g.chamfer_box(0, 4, 0, W, 7, D, "stone", corner=1)
    g.box(2, 0, 3, W - 2, 4, D - 3, shade)
    g.box(4, 1, 4, W - 4, 4, D - 4, mid)
    g.paint(g.solid & (g.Y == 6), "grass")
    g.box(0, 6, 5, W, 7, 11, "stone.light")
    for x in range(1, W, 6):
        g.box(x, 6, 7, x + 3, 7, 9, light)
    g.paint(g.solid & (g.Y == 4), "stone.shade")
    for x in (2, 12, 19, 29):
        for z in (1, D - 2):
            top = shard(g, x, z, 7, 3, 9, lean=(0, -1 if z < 8 else 1), role=role, q=1, lit=False, tip="glow" if lamps else "trim")
    for z in (1, D - 2):
        g.box(2, 12, z, W - 2, 13, z + 1, light)
        g.box(2, 10, z, W - 2, 11, z + 1, mid)
    rng = ctx.rng
    for x in range(5, W - 4, 5):
        icicle(g, x, int(rng.integers(5, D - 5)), 3, 2, int(rng.integers(3, 5)), role=role)
