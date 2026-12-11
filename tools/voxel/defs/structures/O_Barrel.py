"""O_Barrel_A (hooped barrel with a lid) and O_Barrel_B (open barrel brim-full of paint). Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Barrel",
    "category": "prop",
    "tags": ["barrel", "decor", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (8, 10, 8),
    "budget": 200,
    "voxel": 0.25, "tier": "F", "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    A = ctx.params["variant"] == "A"
    # bulging stepped profile: 6 wide at the ends, 8 at the belly
    g.chamfer_box(1, 0, 1, 7, 2, 7, "wood", corner=1)
    g.chamfer_box(0, 2, 0, 8, 8, 8, "wood", corner=2)
    g.chamfer_box(1, 8, 1, 7, 10, 7, "wood", corner=1)
    m = g.is_("wood")
    boards_x(g, m, width=2, seed=4, grain=0.0)
    for y in (1, 3, 6, 8):                                                           # iron hoops
        ring = m & (g.Y == y)
        g.paint(ring, "metal")
        g.paint(ring & (H(g, g.X, g.Z, 0, 63) < 0.3), "metal.shade")
    if A:
        g.paint(m & (g.Y == 9), "wood.light")
        g.paint(m & (g.Y == 9) & ((g.X == 3) | (g.X == 4)), "wood")
    else:
        g.box(1, 9, 1, 7, 10, 7, None)
        g.box(2, 8, 2, 6, 9, 6, "accent")                                            # paint filled to the brim
        g.paint(region(g, 2, 8, 2, 6, 9, 6) & (H(g, g.X, g.Z, 0, 64) < 0.3), "accent.light")
        g.paint(region(g, 2, 8, 2, 4, 9, 4) & (H(g, g.X, g.Z, 0, 65) < 0.5), "flower_a")
        g.set(7, 5, 3, "accent")                                                     # a drip down the side
        g.set(7, 4, 3, "accent")
    moss(g, g.is_("wood") & (g.Y < 3), role="grass", chance=0.15, seed=5)


META["size"] = double(META["size"]) if True else META["size"]
build = build_half(build)
