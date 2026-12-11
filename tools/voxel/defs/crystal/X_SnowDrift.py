"""Snow drift: soft stepped mounds of frost with lighter crests. Variants A plain drifts, B with a sledge track cut through,
C with ice shards and stones poking out. About 16 x 5 x 12 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_SnowDrift", "category": "prop", "tags": ["crystal", "decor", "walkable"], "island": "crystal",
    "islands": ["crystal"], "size": (32, 12, 24), "budget": 1200,
    "variants": {"A": {"kind": "plain"}, "B": {"kind": "track"}, "C": {"kind": "shards"}},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["kind"]
    n = noise.value2d(W, D, 9.0, g.seed + 1, octaves=2)
    xs = np.arange(W)[:, None]
    zs = np.arange(D)[None, :]
    edge = np.minimum(np.minimum(xs, W - 1 - xs) / 7.0, np.minimum(zs, D - 1 - zs) / 6.0).clip(0, 1)
    hgt = np.round((1 + n * 9 * edge ** 0.7) / 2).astype(int) * 2
    hgt = np.where(edge > 0.02, np.maximum(hgt, 2), 0)
    if k == "track":
        # sledge track: two runners curving across the drift, cut 2 voxels into it
        zc = (D / 2 + 4 * np.sin(xs / 5.0)).astype(float)
        for off in (-2.5, 2.5):
            band = np.abs(zs - (zc + off)) < 1.0
            hgt = np.where(band & (xs > 3) & (xs < W - 4), np.maximum(hgt - 2, 2), hgt)
    g.heightfield(hgt, "grass")
    top = g.exposed_top()
    g.paint(top & (g.Y >= 6), "grass.light")
    g.paint(g.solid & (g.Y < 2), "grass.shade")
    g.speckle(g.is_any("grass"), "grass.shade", 0.08, seed=2)
    if k == "track":
        g.paint(top & g.is_("grass") & (hgt[:, None, :] < 4) & (g.Y < 4), "leaf.light")
    if k == "shards":
        shard(g, 20, 7, 3, 3, 9, lean=(2, 0), role="leaf", q=1)
        shard(g, 10, 15, 3, 3, 7, lean=(-1, 1), role="leaf_alt", q=1)
        g.box(6, 3, 5, 9, 5, 8, "rock"); g.box(24, 3, 15, 28, 6, 18, "rock")
