"""Tall ice spire for skylines: a banded prism with a glowing vein, buttress shards at its foot and a frosted plinth.
Variants: A single spire, B twin spires, C stepped three-tier spire. About 12 x 36 x 12 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_IceSpire_L", "category": "rock", "tags": ["crystal", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (28, 76, 28), "budget": 2500,
    "variants": {"A": {"kind": "single", "roles": ["leaf", "leaf_alt"]}, "B": {"kind": "twin", "roles": ["leaf", "leaf_alt"]},
                 "C": {"kind": "tiers", "roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    k, r = ctx.params["kind"], ctx.params["roles"]
    mound(g, 14, 14, 9, 8, 4, "rock", seed=1)
    if k == "single":
        shard(g, 14, 14, 3, 11, 70, lean=(2, 0), role=r[0], taper_from=0.7, glow=True, pt=1.0)
        shard(g, 6, 18, 3, 5, 22, lean=(-4, 2), role=r[1])
        shard(g, 22, 9, 3, 5, 18, lean=(4, -2), role=r[1])
        shard(g, 21, 20, 3, 4, 13, lean=(3, 3), role=r[0])
    elif k == "twin":
        shard(g, 9, 14, 3, 9, 66, lean=(-3, 0), role=r[0], taper_from=0.68, glow=True)
        shard(g, 19, 13, 3, 8, 50, lean=(4, 0), role=r[1], taper_from=0.6)
        shard(g, 14, 20, 3, 5, 20, lean=(0, 4), role=r[0])
    else:
        shard(g, 14, 14, 3, 12, 28, lean=(0, 0), role=r[0], taper_from=0.8, tip=None, q=4)
        shard(g, 14, 14, 30, 9, 26, lean=(1, 0), role=r[1], taper_from=0.78, tip=None, q=4)
        shard(g, 14, 14, 55, 6, 21, lean=(1, 0), role=r[0], taper_from=0.5, q=4, glow=True)
        shard(g, 5, 18, 3, 5, 17, lean=(-3, 2), role=r[1])
        shard(g, 23, 9, 3, 5, 15, lean=(3, -2), role=r[1])
    rock_skin(g)
