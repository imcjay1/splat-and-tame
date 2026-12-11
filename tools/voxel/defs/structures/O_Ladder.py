"""O_Ladder_R2 / R4 / R8: wall ladders for vertical rises of 2, 4 and 8 studs. Climb face is -X to +X? No: the ladder
leans against a wall on its +Z side and is climbed from -Z; rails 3 studs apart, rungs every 1 stud, standing 2 studs
(4 voxels) proud of nothing (flat). Height = the rise plus 1 stud above the top so the player can step off. The mesh is a
thin frame; the loader adds a TrussPart/ClimbDetector if wanted. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

RISES = {"R2": 2, "R4": 4, "R8": 8}
META = {
    "name": "O_Ladder",
    "category": "prop",
    "tags": ["ladder", "climb", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (8, RISES[p["variant"]] * 2 + 3, 4),
    "budget": 700,
    "variants": {k: ({"meta": {"voxel": 0.25, "tier": "F"}} if k in ("R2", "R4") else {}) for k in RISES},
}


def build(g, ctx):
    W, Hh, D = g.shape
    for x in (0, W - 2):
        g.box(x, 0, 1, x + 2, Hh, 3, "wood")
        m = region(g, x, 0, 1, x + 2, Hh, 3)
        g.paint(m & ((g.Y // 3) % 2 == 0), "wood.light")
        g.paint(m & (g.Y == 0), "wood.shade")
        g.set(x, Hh - 1, 1, "wood.light")
    for y in range(2, Hh - 2, 2):
        g.box(2, y, 1, W - 2, y + 1, 2, "bark")
        g.paint(region(g, 2, y, 1, W - 2, y + 1, 2), "bark.light" if y % 4 else "bark")
    g.box(2, 1, 2, W - 2, 2, 3, "bark") if False else None
    for x in (0, W - 2):                                          # wall brackets
        for y in range(3, Hh - 2, 8):
            g.box(x, y, 3, x + 2, y + 1, 4, "metal")


META["size"] = double(META["size"])
build = build_half(build)
