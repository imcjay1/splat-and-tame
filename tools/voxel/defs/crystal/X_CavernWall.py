"""Cavern wall: a rock face with a stepped overhang, a fringe of stalactite icicles under it and crystals at its foot.
About 16 x 20 x 5 studs. Variants A ice, B lilac. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CavernWall", "category": "cliff", "tags": ["cliff", "crystal", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 40, 10), "budget": 2000,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    ro = ctx.params["roles"]
    g.box(0, 0, 3, 32, 36, 10, "rock")
    g.box(0, 26, 1, 32, 36, 3, "rock")
    g.chamfer_box(0, 34, 0, 32, 40, 10, "rock", corner=2)
    g.strata([(3, "rock.shade"), (16, "rock"), (28, "stone"), (99, "rock")], wobble=1, scale=4, under=("rock",))
    rng = ctx.rng
    for x in range(2, 31, 4):
        icicle(g, x, 2, 33, 3, int(rng.integers(5, 13)), role=ro[0])
    g.grass_cap("grass", depth=2, drip=2, drip_chance=0.5, light_chance=0.2, under=("rock", "stone", "rock.shade"))
    shard(g, 5, 3, 0, 4, 12, lean=(-1, -1), role=ro[0], q=1)
    shard(g, 26, 3, 0, 5, 15, lean=(1, -1), role=ro[1], q=1)
    shard(g, 14, 3, 0, 3, 8, lean=(0, -1), role=ro[1], q=1)
