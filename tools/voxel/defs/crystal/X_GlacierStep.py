"""Glacier step: a giant stepped ice mass, banded in blue, pale and deep blue, frost on every tread, crevasses cut in the
risers, icicle drips at the ledges and a few shards on top. About 32 x 22 x 24 studs. Variants A four tiers, B three tiers
with crystals. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GlacierStep", "category": "cliff", "tags": ["cliff", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal"], "size": (64, 52, 48), "budget": 4500,
    "variants": {"A": {"tiers": 4, "cry": False}, "B": {"tiers": 3, "cry": True}},
}


def build(g, ctx):
    W, H, D = g.shape
    n = ctx.params["tiers"]
    th = 40 // n if n == 4 else 13
    rng = ctx.rng
    zs = []
    for i in range(n):
        z0 = i * (40 // n)
        zs.append(z0)
        g.chamfer_box(i * 6, 0, z0, W - i * 2, (i + 1) * th, D, "leaf", corner=3)
    g.strata([(6, "leaf.shade"), (14, "leaf"), (20, "leaf.light"), (28, "leaf"), (99, "leaf.light")], wobble=2, scale=5, under=("leaf",))
    g.speckle(g.is_any("leaf", "leaf.light"), "leaf.shade", 0.04, seed=1)
    g.paint(g.exposed_top(), "grass")
    g.speckle(g.is_("grass"), "grass.light", 0.3, seed=3)
    g.speckle(g.is_("grass"), "grass.shade", 0.1, seed=4)
    for i in range(n):
        z0 = zs[i]
        top = (i + 1) * th
        for k in range(3):
            x = int(rng.integers(i * 6 + 6, W - i * 2 - 6))
            if i > 0:
                g.box(x, top - th + 1, z0, x + 1, top, z0 + 3, "leaf.shade")
            else:
                g.box(x, 2, 0, x + 1, top, 3, "leaf.shade")
        for x in range(i * 6 + 5, W - i * 2 - 4, 7):
            icicle(g, x, z0 + 1, top - 3, 3, int(rng.integers(4, 8)), role="leaf")
        g.set(int(rng.integers(i * 6 + 8, W - i * 2 - 8)), top - 4, z0, "glow")
        for k in range(2):
            sx = int(rng.integers(i * 6 + 4, W - i * 2 - 12)); sz = z0 + int(rng.integers(2, 10))
            sw, sh = int(rng.integers(4, 9)), int(rng.integers(3, 7))
            g.chamfer_box(sx, top, sz, sx + sw, top + sh, sz + sw, "leaf.light", corner=1)
            g.paint(g.exposed_top() & (g.Y == top + sh - 1), "trim")
    if ctx.params["cry"]:
        top = n * th
        shard(g, 24, 38, top, 6, 18, lean=(-1, 0), role="leaf_alt", q=2)
        shard(g, 36, 40, top, 5, 13, lean=(1, 1), role="leaf", q=1)
        shard(g, 16, 34, top, 4, 9, lean=(-2, 0), role="leaf", q=1)
