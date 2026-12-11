"""P_RebirthShrine_A: rebirth shrine, 6 x 6 studs footprint, 19 studs tall. A stepped plinth, four slim columns, a stepped
shingle roof with a gold finial and, floating on a ring-topped pedestal in the middle, a Neon orb (4 x 4 x 4 voxels, 2
studs, the only big glow). Front faces -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_RebirthShrine",
    "category": "prop",
    "tags": ["shrine", "plot", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (12, 40, 12),
    "budget": 1500,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.chamfer_box(0, 0, 0, 12, 2, 12, "stone", corner=2)
    g.chamfer_box(1, 2, 1, 11, 5, 11, "stone", corner=1)
    g.chamfer_box(2, 5, 2, 10, 7, 10, "stone.light", corner=1)
    for (x, z) in ((2, 2), (8, 2), (2, 8), (8, 8)):
        g.box(x, 7, z, x + 2, 28, z + 2, "stone")
        g.box(x - 1, 7, z - 1, x + 3, 8, z + 3, "stone.light")
        g.box(x - 1, 27, z - 1, x + 3, 28, z + 3, "stone.light")
    # roof tiers
    g.chamfer_box(0, 28, 0, 12, 30, 12, "roof", corner=2)
    g.chamfer_box(1, 30, 1, 11, 32, 11, "roof", corner=2)
    g.chamfer_box(3, 32, 3, 9, 34, 9, "roof", corner=1)
    g.box(5, 34, 5, 7, 36, 7, "roof.light")
    g.box(5, 36, 5, 7, 40, 7, "gold")
    shingles(g, g.is_any("roof", "roof.light") & (g.Y < 34), 28, tile=3, rows=2, seed=5)
    # pedestal with a gold ring, floating orb
    g.chamfer_box(4, 7, 4, 8, 14, 8, "stone", corner=1)
    g.box(3, 14, 3, 9, 15, 9, "gold")
    g.box(4, 15, 4, 8, 16, 8, "gold.shade")
    g.box(4, 18, 4, 8, 22, 8, "glow")                                       # the orb
    for (x, z) in ((5, 5),):
        pass
    ashlar(g, region(g, 2, 7, 2, 10, 28, 10) & g.is_("stone"), course=2, lens=(2, 3), seed=9, joint_chance=0.5)
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    # small glow studs on the plinth step
    for (x, z) in ((3, 1), (8, 1), (3, 10), (8, 10)):
        g.set(x, 5, z, "glow")
