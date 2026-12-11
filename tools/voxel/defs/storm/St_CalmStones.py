"""Calm stones: three smooth upright standing stones with a faint glowing glyph and a flat altar slab, the still centre of
the Eye of the Storm. About 10 x 10 x 12 studs. Variants A trio, B ring of five, C with a glowing altar. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CalmStones", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 28, 24), "budget": 2200,
    "variants": {"A": {"n": 3}, "B": {"n": 5}, "C": {"n": 3, "altar": True}},
}


def build(g, ctx):
    n = ctx.params["n"]
    plinth(g, 12, 12, 11.5, 11.5, 3, "stone", seed=1, th=2, shrink=0.1)
    for i in range(n):
        a = i * 6.283 / n + 0.4
        x = int(12 + np.cos(a) * 8); z = int(12 + np.sin(a) * 8)
        h = 18 + (i * 5) % 7
        g.chamfer_box(x - 2, 3, z - 2, x + 3, h, z + 3, "stone", corner=1)
        g.chamfer_box(x - 1, h, z - 1, x + 2, h + 2, z + 2, "stone.light", corner=1)
        g.box(x, 8, z - 2, x + 1, 14, z - 1, "glow") if i % 2 == 0 else g.box(x - 2, 9, z, x - 1, 13, z + 1, "glow")
    if ctx.params.get("altar"):
        g.chamfer_box(8, 3, 8, 17, 6, 17, "rock", corner=2); g.box(10, 6, 10, 15, 7, 15, "glow")
