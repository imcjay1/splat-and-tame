"""Star sparkle: a slate stalk on a frosted footing carrying a flat star with a Neon heart, for the Starfrost Ridge walk.
About 7 x 11 x 7 studs. Variants A four-point star, B eight-point star, C three small stars at different heights.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_StarSparkle", "category": "prop", "tags": ["crystal", "decor"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (14, 24, 14), "budget": 700,
    "variants": {"A": {"pts": 4}, "B": {"pts": 8}, "C": {"pts": 0}},
}


def star(g, cx, cy, z, arm, pts, role="trim"):
    for i in range(-arm, arm + 1):
        w_ = 1 if abs(i) > arm // 2 else 2
        g.box(cx + i, cy, z, cx + i + 1, cy + w_, z + 2, role) if False else None
    g.box(cx - arm, cy, z, cx + arm + 1, cy + 1, z + 2, role)
    g.box(cx, cy - arm, z, cx + 1, cy + arm + 1, z + 2, role)
    g.box(cx - arm // 2, cy - arm // 2, z, cx + arm // 2 + 1, cy + arm // 2 + 1, z + 2, role)
    if pts == 8:
        for d in range(1, arm):
            for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                g.box(cx + sx * d, cy + sy * d, z, cx + sx * d + 1, cy + sy * d + 1, z + 2, role + ".light" if role != "trim" else "leaf.light")
    g.box(cx, cy, z - 1 if z > 0 else z, cx + 1, cy + 1, z + 3, "glow")


def build(g, ctx):
    pts = ctx.params["pts"]
    g.chamfer_box(3, 0, 3, 11, 2, 11, "rock", corner=2)
    if pts:
        g.box(6, 2, 6, 8, 12, 8, "bark")
        g.box(5, 2, 5, 9, 4, 9, "stone")
        star(g, 7, 16, 6, 5, pts)
    else:
        for (x, y, a) in ((4, 15, 3), (10, 19, 3), (8, 11, 2)):
            g.box(x, 2, 6, x + 1, y - a, 8, "bark")
            star(g, x, y, 6, a, 4)
    g.grass_cap("grass", depth=1, drip=0, under=("rock", "stone"))
