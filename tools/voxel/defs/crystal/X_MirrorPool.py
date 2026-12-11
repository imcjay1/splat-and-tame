"""Mirror pool: a still pool of Glass water in a stepped stone and frost rim, for the Mirror Lake and Glint Pools stages.
16 studs square. Variants A round rim, B square lilac rim with corner crystals, C with floating ice plates. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_MirrorPool", "category": "tile", "tags": ["ground", "water", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 8, 32), "ground_y": 4, "budget": 1200,
    "variants": {"A": {"kind": "round"}, "B": {"kind": "square"}, "C": {"kind": "plates"}},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["kind"]
    c = 16
    if k == "square":
        g.chamfer_box(0, 0, 0, W, 4, D, "stone", corner=3)
        g.box(5, 2, 5, 27, 4, 27, None)
        g.box(5, 1, 5, 27, 2, 27, "leaf.shade")
        g.box(6, 2, 6, 26, 3, 26, "water")
    else:
        g.chamfer_box(0, 0, 0, W, 4, D, "stone", corner=9)
        g.chamfer_box(5, 2, 5, 27, 4, 27, None, corner=6)
        g.chamfer_box(5, 1, 5, 27, 2, 27, "leaf.shade", corner=6)
        g.chamfer_box(6, 2, 6, 26, 3, 26, "water", corner=6)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    g.paint(g.exposed_top() & g.is_("stone"), "grass")
    g.speckle(g.is_("grass"), "grass.light", 0.3, seed=2)
    g.paint(g.is_("stone") & (g.Y == 0), "stone.shade")
    if k == "square":
        for (x, z, r) in ((3, 3, "leaf_alt"), (28, 3, "leaf"), (3, 28, "leaf"), (28, 28, "leaf_alt")):
            shard(g, x, z, 4, 3, 7, lean=((x - 16) * 0.1, (z - 16) * 0.1), role=r, q=1, lit=False)
    if k == "plates":
        for (x, z, r) in ((12, 11, 4), (19, 19, 3), (21, 10, 2)):
            g.chamfer_box(x - r, 3, z - r, x + r, 4, z + r, "leaf.light", corner=max(1, r - 1))
        shard(g, 4, 5, 4, 3, 8, lean=(-1, -1), role="leaf", q=1)
        shard(g, 27, 26, 4, 3, 6, lean=(1, 1), role="leaf_alt", q=1)
