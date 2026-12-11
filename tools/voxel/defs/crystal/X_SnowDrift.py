"""Snow drift: layered mounds with a deep ice-blue foot, pale mid and bright crests so they read against frost ground.
Variants A plain, B sledge track, C with ice shards and stones. About 16 x 5 x 12 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_SnowDrift", "category": "prop", "tags": ["crystal", "decor", "walkable"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 12, 24), "budget": 1500,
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
        zc = (D / 2 + 4 * np.sin(xs / 5.0)).astype(float)
        for off in (-2.5, 2.5):
            band = np.abs(zs - (zc + off)) < 1.0
            hgt = np.where(band & (xs > 3) & (xs < W - 4), np.maximum(hgt - 2, 2), hgt)
    g.heightfield(hgt, "snow")
    g.paint(g.solid & (g.Y < 2), "ice")
    g.paint(g.solid & (g.Y >= 2) & (g.Y < 4), "ice.light")
    g.paint(g.exposed_top() & (g.Y >= 4), "snow")
    g.paint(g.exposed_top() & (g.Y >= 8), "snow.light")
    edge_hi(g, ("ice.light",), "snow")
    if k == "track":
        g.paint(g.exposed_top() & (hgt[:, None, :] < 4) & (g.Y < 4), "ice")
    if k == "shards":
        facet_shard(g, 20, 7, 3, 4, 3, 11, "ice", lean=(2, 0), slant=1)
        facet_shard(g, 10, 15, 3, 4, 3, 9, "leaf_alt", lean=(-1, 1), slant=-1)
        g.chamfer_box(5, 3, 4, 10, 6, 9, "rock", corner=1); g.chamfer_box(24, 3, 15, 29, 7, 20, "rock", corner=1)
        g.paint(g.exposed_top() & g.is_("rock"), "rock.light")
