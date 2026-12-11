"""Props: O_Crate_A (plank crate), O_Crate_B (open crate of apples), O_Barrel_A (hooped barrel), O_Barrel_B (open barrel
with paint). Built as one def with four variants so the names are KitIds O_Crate_*/O_Barrel_* via the META name rule:
this file is O_Crate; see O_Barrel.py for barrels."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Crate",
    "category": "prop",
    "tags": ["crate", "decor", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (8, 8, 8),
    "budget": 200,
    "voxel": 0.25, "tier": "F", "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    A = ctx.params["variant"] == "A"
    g.box(0, 0, 0, 8, 8, 8, "wood")
    face = region(g, 0, 0, 0, 8, 8, 8)
    boards_y(g, face, width=2, seed=5, nails=False)
    # frame: corner posts and top/bottom rails in the darker timber, a diagonal brace on front and back
    for x in (0, 6):
        for z in (0, 6):
            g.box(x, 0, z, x + 2, 8, z + 2, "bark")
    for y0 in (0, 6):
        g.box(0, y0, 0, 8, y0 + 2, 2, "bark")
        g.box(0, y0, 6, 8, y0 + 2, 8, "bark")
        g.box(0, y0, 0, 2, y0 + 2, 8, "bark")
        g.box(6, y0, 0, 8, y0 + 2, 8, "bark")
    for i in range(4):
        for zz in (0, 7):
            g.box(2 + i, 2 + i, zz, 3 + i, 3 + i, zz + 1, "bark.shade")
            g.box(5 - i, 2 + i, zz, 6 - i, 3 + i, zz + 1, "bark") if A and False else None
    g.paint(g.is_("bark") & (g.Y == 7), "bark.light")
    if not A:
        g.box(1, 5, 1, 7, 8, 7, None)                                                # open top, apples inside
        g.box(1, 5, 1, 7, 6, 7, "wood.shade")
        g.box(1, 6, 1, 7, 7, 7, "flower_a")
        r = H(g, g.X, g.Z, 0, 61)
        g.paint(g.is_("flower_a") & (r < 0.25), "flower_a.shade")
        g.paint(g.is_("flower_a") & (r > 0.85), "leaf")
    moss(g, g.is_any("wood", "bark"), role="grass", chance=0.1, seed=3)
    # stencil mark on the lid/front for the plain crate: three paint dabs
    if A:
        g.paint(region(g, 3, 3, 0, 5, 5, 1), "trim")


META["size"] = double(META["size"]) if True else META["size"]
build = build_half(build)
