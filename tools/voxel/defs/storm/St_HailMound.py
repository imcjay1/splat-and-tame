"""Hail mound: a heap of icy white hailstones piled against a slate rock, glints of teal and a few strays. About 10 x 10 x 6
studs. Variants A small, B big, C with a split stone. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_HailMound", "category": "rock", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 14, 24), "budget": 1800,
    "variants": {"A": {"s": 0.7}, "B": {"s": 1.0}, "C": {"s": 0.9}},
}


def build(g, ctx):
    s = ctx.params["s"]; rng = ctx.rng
    g.chamfer_box(3, 0, 3, 21, 4, 21, "rock", corner=4)
    r = 8 * s
    for i in range(int(14 * s) + 6):
        a = rng.random() * 6.283; d = rng.random() * r
        x = int(12 + np.cos(a) * d); z = int(12 + np.sin(a) * d)
        h = int(max(2, (r - d) * 0.9)) + 3
        sz = int(rng.integers(2, 4))
        g.chamfer_box(x - sz // 2, 3, z - sz // 2, x + sz // 2 + 1, min(h + sz, 14), z + sz // 2 + 1, "snow" if i % 3 else "snow.light", corner=1)
    g.speckle(g.is_any("snow", "snow.light"), "glow", 0.04, seed=1)
    if ctx.name.endswith("_C"):
        g.chamfer_box(14, 3, 6, 22, 13, 13, "rock", corner=2); g.box(17, 3, 6, 18, 13, 13, "ink")
    slate_skin(g, drip=0)
