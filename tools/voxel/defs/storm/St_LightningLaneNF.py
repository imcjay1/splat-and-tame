"""Neon-free variant (teal accent2 instead of Neon glow): Lightning lane: a 16 stud walkable path tile of slate flags with a jagged glowing teal bolt inlaid along it. Variants A
straight, B with a branch, C with a yellow node. Edges flush with the 16 stud tile. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_LightningLaneNF", "category": "path", "tags": ["path", "walkable", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 3, 32), "budget": 900, "ground_y": 3,
    "variants": {"A": {"k": 0}, "B": {"k": 1}, "C": {"k": 2}},
}


def build(g, ctx):
    k = ctx.params["k"]
    g.box(0, 0, 0, 32, 3, 32, "stone")
    g.bricks(g.is_("stone"), ("stone", "stone.light", "rock", "stone"), length=6, height=4, seed=3)
    g.box(0, 2, 0, 32, 3, 32, None)
    g.box(0, 2, 0, 32, 3, 32, "stone")
    pts = [(14, 0), (18, 6), (12, 12), (19, 18), (13, 24), (17, 32)]
    for (a, b) in zip(pts, pts[1:]):
        n = max(abs(b[1] - a[1]), 1)
        for t in range(n):
            x = int(a[0] + (b[0] - a[0]) * t / n); z = a[1] + t
            g.box(x, 2, z, x + 2, 3, z + 1, "accent2")
            g.box(min(x, b[0]), 2, z, max(x, b[0]) + 2, 3, z + 1, "accent2") if t == n - 1 else None
    if k == 1:
        for t in range(8):
            g.box(19 + t, 2, 18 + t // 2, 20 + t, 3, 19 + t // 2, "accent2")
    if k == 2:
        g.box(13, 2, 13, 19, 3, 19, "accent"); g.box(15, 2, 15, 17, 3, 17, "accent2")
    g.box(0, 0, 0, 32, 1, 32, "rock.shade")
