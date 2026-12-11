"""Paint-splattered wagons: A hand cart with three paint buckets and a brush, B cart carrying a big paint tank on its
side with a tap and drip, C cart piled with flowers and paint pots. Wheels left and right, handle toward the front
(-Z). 7 x 14 studs, 8 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PaintWagon", "category": "prop", "tags": ["decor", "wagon", "paint", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (22, 20, 32),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 11
    # bed and low side rails
    wood_box(g, 3, 5, 8, 19, 7, 28, "wood", axis="x", width=2, seed=1)
    for (x0, x1, z0, z1) in ((3, 5, 8, 28), (17, 19, 8, 28), (3, 19, 8, 10), (3, 19, 26, 28)):
        wood_box(g, x0, 7, z0, x1, 11, z1, "wood", axis="x", width=2, seed=2)
    # axle and wheels (r 5)
    g.box(1, 4, 14, 21, 6, 17, "bark.shade") if False else None
    g.box(3, 4, 15, 19, 5, 17, "bark")
    for x0 in (1, 19):
        wheel(g, x0 + 1.5, 5, 5, 13, 19, rim="bark", spoke="wood.light", hub="gold") if False else None
        d2 = (g.Y + .5 - 5) ** 2 + (g.Z + .5 - 16) ** 2
        m = (g.X >= x0) & (g.X < x0 + 3)
        g.fill(m & (d2 <= 25), "wood")
        g.fill(m & (d2 <= 4), None)
        g.fill(m & (d2 <= 25) & (d2 > 12), "bark")
        g.fill(m & (d2 <= 2.5), "gold")
        g.paint(m & (d2 <= 25) & (d2 > 2.5) & (np.abs(g.Y + .5 - 5) < 0.9), "wood.light")
        g.paint(m & (d2 <= 25) & (d2 > 2.5) & (np.abs(g.Z + .5 - 16) < 0.9), "wood.light")
    # pull handle
    g.box(8, 5, 2, 9, 7, 9, "bark")
    g.box(13, 5, 2, 14, 7, 9, "bark")
    g.box(8, 6, 1, 14, 8, 3, "bark.light")
    # paint job: a few big hand-flung splats on the sides, not noise
    for (x, y, z, r, col) in ((3, 9, 13, 2.6, "flower_a"), (3, 8, 22, 2.0, "cloth"), (18, 9, 20, 2.8, "flower_b"),
                              (18, 8, 12, 1.8, "roof")):
        m = ((g.Y + .5 - y) ** 2 + (g.Z + .5 - z) ** 2 <= r * r) & (g.X >= x - 1) & (g.X <= x + 1) & g.is_any(
            "wood", "wood.light", "wood.shade") & ((g.X == x - 1) | (g.X == x) | (g.X == x + 1))
        g.paint(m & ((g.X == 3) | (g.X == 18)), col)
    g.paint(g.is_any("wood", "wood.light", "wood.shade") & (g.Y == 6) & (g.Z < 9), "flower_a")
    if v == "A":
        for x, z, col in ((6, 11, "flower_a"), (11, 15, "cloth"), (7, 19, "roof")):
            g.cylinder(x + 1, z + 1, 3, 7, 14, "metal")
            g.cylinder(x + 1, z + 1, 2, 13, 14, col)
            g.paint(g.is_("metal") & (g.Y == 13), "metal.light")
            g.box(x - 1, 11, z, x, 14, z + 1, col) if False else None
        g.box(14, 11, 21, 15, 12, 26, "wood") if False else None
        g.box(14, 7, 22, 15, 8, 27, "wood.light")
        g.box(14, 7, 27, 16, 8, 28, "flower_a") if False else None
    elif v == "B":
        # tank on its side, axis along Z
        d2 = (g.X + .5 - 11) ** 2 + (g.Y + .5 - 11) ** 2
        t = (d2 <= 20) & (g.Z >= 10) & (g.Z < 26)
        g.fill(t, "flower_a")
        g.paint(g.is_("flower_a") & ((g.Z == 12) | (g.Z == 23)), "metal")
        g.paint(g.is_("flower_a") & (g.Y > 14), "flower_a.light")
        g.paint(g.is_("flower_a") & (g.Y < 8), "flower_a.shade")
        g.paint(t & (g.Z == 10), "flower_a.shade")
        g.box(10, 14, 17, 12, 16, 19, "metal")   # filler cap on top
        # tap on the front and a drip + puddle down onto the ground
        g.box(10, 8, 8, 12, 10, 10, "metal")
        g.box(10, 5, 8, 12, 8, 9, "flower_a")
        g.set(11, 3, 8, "flower_a")
        splat(g, 11, 6, 0, 2.5, "flower_a", seed=8, arms=5) if False else None
    else:
        for x, z, col in ((5, 12, "flower_a"), (13, 12, "cloth")):
            g.chamfer_box(x, 7, z, x + 4, 13, z + 4, col, corner=1)
        g.box(9, 11, 18, 14, 12, 23, "flower_a") if False else None
        for i, (x, z) in enumerate(((5, 19), (8, 21), (12, 19), (15, 22), (10, 24), (6, 24))):
            flower(g, x, 7, z, 3 + i % 3, ("flower_a", "cloth", "flower_b")[i % 3], "gold", leaf=False)
        g.speckle(g.is_("leaf"), "leaf.light", 0.2)
