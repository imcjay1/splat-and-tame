"""Frozen waterfall wall hero: a frosted rock cliff with five fused ice-fall columns bulging toward the base, an icicle fringe
at the lip, an ice pool with lumps at the foot and one glowing vein (a single Neon part). About 32 x 36 x 14 studs. Variants A, B, C
differ in column layout and tint. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrozenFallWall", "category": "cliff", "tags": ["cliff", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (64, 72, 28), "budget": 5000,
    "variants": {"A": {"s": 1, "tint": ["ice.light", "ice", "glass.light"]}, "B": {"s": 2, "tint": ["ice", "glass.light", "ice.light"]}, "C": {"s": 3, "tint": ["glass.light", "ice.light", "leaf_alt.light"]}},
}


def build(g, ctx):
    W, H, D = g.shape
    p = ctx.params; rng = np.random.default_rng(p["s"] * 17)
    g.chamfer_box(0, 0, 9, W, H - 4, D, "rock", corner=3)
    for x in range(2, W - 6, 8):                       # jagged crest
        g.box(x, H - 4, 12, x + int(rng.integers(4, 8)), H - 4 + int(rng.integers(2, 7)), D - 2, "rock")
    g.chamfer_box(0, 0, 0, W, 5, D, "rock", corner=4)
    rock_skin(g)
    cols = [(5, 10), (16, 8), (25, 12), (39, 9), (49, 10)]
    for ci, (x0, wd) in enumerate(cols):
        top = H - 8 - int(rng.integers(0, 5))
        for y in range(5, top, 6):
            t = y / H
            z0 = max(0, int(7 - 6 * t) - int(rng.integers(0, 2)))
            tint = p["tint"][(y // 6 + ci) % 3]
            ww = wd + int((1 - t) * 3)
            g.chamfer_box(x0 - int((1 - t) * 1), y, z0, x0 - int((1 - t) * 1) + ww, min(y + 7, top), 13, tint, corner=2)
        icicle(g, x0 + wd // 2, 4, top, wd - 2, int(rng.integers(8, 14)), role="ice")
    for x in range(8, W - 8, 11):                      # lip icicles
        icicle(g, x, 10, H - 5, 3, int(rng.integers(5, 10)), role="ice")
    g.chamfer_box(2, 0, 0, W - 2, 4, 14, "ice", corner=4)
    for (x, z, s) in ((8, 2, 6), (30, 1, 7), (50, 3, 5), (20, 4, 4)):
        g.chamfer_box(x, 4, z, x + s, 4 + s - 1, z + s - 1, "ice.light", corner=1)
    g.paint(g.exposed_top() & g.is_any("ice", "glass.light", "ice.light"), "snow")
    edge_hi(g, ("ice", "glass.light"), "ice.light")
    for y in range(14, 44):
        if y % 4 != 3:
            ys = np.where(g.solid[32, y, :])[0]
            if len(ys):
                g.set(32, y, int(ys.min()), "glow")
