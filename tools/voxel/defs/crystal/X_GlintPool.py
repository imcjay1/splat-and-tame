"""Glint pool: a rim-set pool of pale ice cut by glowing cracks and a few Neon sparks, the glowing ice pools of Glass Reach.
16 studs square. Variants A blue rim, B lilac rim. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlintPool", "category": "tile", "tags": ["ground", "water", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 8, 32), "ground_y": 4, "budget": 1200,
    "variants": {"A": {"rim": "stone"}, "B": {"rim": "leaf_alt"}},
}


def build(g, ctx):
    W, H, D = g.shape
    rim = ctx.params["rim"]
    g.chamfer_box(0, 0, 0, W, 4, D, "stone", corner=9)
    g.chamfer_box(5, 2, 5, 27, 4, 27, None, corner=6)
    g.chamfer_box(5, 1, 5, 27, 3, 27, "leaf.light", corner=6)
    g.chamfer_box(6, 2, 6, 26, 3, 26, "grass", corner=6)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    if rim != "stone":
        g.patches(g.is_("stone"), rim, scale=3.5, threshold=0.5)
    g.paint(g.exposed_top() & g.is_("stone"), "grass")
    g.speckle(g.is_("grass"), "grass.light", 0.3, seed=2)
    # glowing cracks: a star of 1-voxel lines from the centre, broken into dashes
    rng = ctx.rng
    for i in range(6):
        a = 6.2832 * i / 6 + rng.uniform(-0.2, 0.2)
        for r in range(2, 10):
            x, z = int(16 + np.cos(a) * r), int(16 + np.sin(a) * r)
            if r % 3 != 1:
                g.set(x, 2, z, "glow")
    g.set(16, 2, 16, "glow")
    g.paint(g.is_("stone") & (g.Y == 0), "stone.shade")
    for (x, z, r) in ((3, 3, "leaf_alt"), (28, 29, "leaf")):
        shard(g, x, z, 4, 3, 7, role=r, q=1, lit=False)
