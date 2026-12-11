"""Mine cart: a wooden cart on a short stretch of rail, heaped with crystal shards. About 10 x 7 x 6 studs.
Variants A ice shards, B lilac shards, C mixed with a glowing shard. Front is -Z; rails run along X. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_MineCart", "category": "prop", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (24, 18, 12), "budget": 1200,
    "variants": {"A": {"roles": ["leaf"], "glow": False}, "B": {"roles": ["leaf_alt"], "glow": False}, "C": {"roles": ["leaf", "leaf_alt"], "glow": True}},
}


def build(g, ctx):
    ro = ctx.params["roles"]
    g.box(0, 0, 2, 24, 1, 4, "metal"); g.box(0, 0, 8, 24, 1, 10, "metal")
    for x in range(1, 24, 5):
        g.box(x, 0, 1, x + 2, 1, 11, "wood")
    g.chamfer_box(3, 3, 2, 21, 10, 10, "wood", corner=1)
    g.box(4, 8, 3, 20, 11, 9, None)
    g.box(3, 3, 2, 21, 4, 10, "bark")
    g.box(2, 9, 1, 22, 10, 11, "metal")
    g.planks(g.is_("wood"), ("wood", "wood.shade", "wood"), width=1, axis="y")
    for x in (5, 17):
        for z in (1, 9):
            g.box(x, 1, z, x + 3, 4, z + 2, "bark")
    # heap of shards
    g.box(4, 7, 3, 20, 9, 9, "rock")
    rng = ctx.rng
    for i, (x, z, h) in enumerate(((7, 5, 8), (11, 7, 9), (15, 5, 8), (9, 4, 5), (13, 4, 6), (18, 7, 6))):
        shard(g, x, z, 8, 3, h, lean=((x - 12) * 0.25, (z - 6) * 0.3), role=ro[i % len(ro)], q=1, lit=False)
    if ctx.params["glow"]:
        shard(g, 12, 6, 8, 3, 11, role="leaf", q=1, lit=False, tip="glow")
