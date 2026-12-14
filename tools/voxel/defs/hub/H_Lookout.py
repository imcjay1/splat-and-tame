"""H_Lookout_A (pass 9b): a lookout tower by the Puff Bridge, a height landmark to orient by: a 6 x 6 stud stone base,
a timber frame up to a railed platform at 14 studs, a blue Kaizen roof with a gold finial and a pink pennant, 22 studs
tall. Art only (no stairs; nothing to climb): collision is the base and legs in hub.py. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Lookout",
    "category": "prop",
    "tags": ["hub", "landmark"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (16, 46, 16),
    "budget": 700,
    "variants": {"A": {}},
}


def build(g, ctx):
    W = 16
    g.chamfer_box(1, 0, 1, 15, 6, 15, "stone", corner=1)
    ashlar(g, region(g, 1, 0, 1, 15, 6, 15))
    for (x, z) in ((2, 2), (12, 2), (2, 12), (12, 12)):
        g.box(x, 6, z, x + 2, 28, z + 2, "wood.dark")
    for y in (12, 20):                                     # cross braces
        g.box(2, y, 2, 14, y + 1, 4, "wood")
        g.box(2, y, 12, 14, y + 1, 14, "wood")
        g.box(2, y, 2, 4, y + 1, 14, "wood")
        g.box(12, y, 2, 14, y + 1, 14, "wood")
    g.box(0, 28, 0, W, 29, W, "wood")                      # platform
    g.paint(region(g, 0, 28, 0, W, 29, W), "wood.light")
    for (x0, z0, x1, z1) in ((0, 0, W, 1), (0, W - 1, W, W), (0, 0, 1, W), (W - 1, 0, W, W)):
        g.box(x0, 31, z0, x1, 32, z1, "wood")              # rail
    for (x, z) in ((0, 0), (W - 1, 0), (0, W - 1), (W - 1, W - 1)):
        g.box(x, 29, z, x + 1, 36, z + 1, "wood.dark")      # roof posts
    g.box(-0, 36, 0, W, 37, W, "accent2")                  # roof, stepped
    g.box(2, 37, 2, W - 2, 38, W - 2, "accent2")
    g.box(4, 38, 4, W - 4, 39, W - 4, "accent2")
    g.paint(region(g, 0, 36, 0, W, 37, W), "cloth2")
    g.box(7, 39, 7, 9, 42, 9, "cloth2")                    # finial
    g.box(8, 42, 8, 9, 46, 9, "wood.dark")                 # pennant pole
    g.box(9, 43, 8, 13, 45, 9, "accent")                   # pink pennant
