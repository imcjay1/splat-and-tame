"""Frost bell: a bell hung from a stone beam between two crystal posts, standing on a frosted footing. About 8 x 15 x 6 studs.
Variants A gold bell and ice posts, B glass-blue bell and lilac posts, C gold bell and lilac posts. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrostBell", "category": "prop", "tags": ["crystal", "decor", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (20, 32, 12), "budget": 1500,
    "variants": {"A": {"bell": "gold", "post": "leaf"}, "B": {"bell": "leaf.light", "post": "leaf_alt"}, "C": {"bell": "gold", "post": "leaf_alt"}},
}


def build(g, ctx):
    bell, post = ctx.params["bell"], ctx.params["post"]
    g.chamfer_box(0, 0, 0, 20, 2, 12, "rock", corner=2)
    for x, sg in ((3, 1), (17, -1)):
        shard(g, x, 6, 2, 4, 26, lean=(sg * 2, 0), role=post, q=2, tip=None, taper_from=0.85, depth=5)
        g.box(x - 2, 26, 4, x + 3, 28, 9, "stone")
    g.box(2, 26, 5, 18, 28, 8, "stone.light")
    g.box(9, 22, 5, 11, 26, 8, "metal")
    for i, wd in enumerate((8, 8, 7, 7, 6, 5, 4, 3)):
        yy = 14 + i
        lay(g, 10 - wd // 2, yy, 6 - wd // 2, 10 - wd // 2 + wd, 6 - wd // 2 + wd, bell + ".light" if i < 1 else bell, 1 if wd > 4 else 0)
    g.box(9, 12, 5, 11, 14, 7, "glow")
    g.grass_cap("grass", depth=1, drip=1, under=("rock",))
