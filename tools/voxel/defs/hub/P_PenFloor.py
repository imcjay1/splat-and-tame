"""P_PenFloor_A: pen floor dressing, 26 x 26 studs, flat (0.5 stud) straw bed with hay clumps and tufts in the edge band,
four wooden water troughs with a Glass water surface and four feed bowls. The middle 20 x 20 studs and the front
(-Z) gate gap stay flat. Nothing over 1 stud. Walk-through. Anchor = pen top centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_PenFloor",
    "category": "tile",
    "tags": ["pen", "plot", "decor"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (52, 3, 52),
    "budget": 1200,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, 1, D, "cloth")
    base = g.is_("cloth")
    n = noise.value2d(W, D, 5.0, g.seed + 1, octaves=2)[:, None, :]
    r = H(g, g.X, g.Y, g.Z, 51)
    g.paint(base & (n > 0.6), "path")
    g.paint(base & (n < 0.3), "cloth.shade")
    g.paint(base & (r > 0.88), "path.light")
    g.paint(base & (r < 0.07), "path.shade")
    # straw strands: short light lines
    g.paint(base & (((g.X * 3 + g.Z) % 7 == 0) & (r > 0.5)), "path.light")
    edge = (g.X < 7) | (g.X >= W - 7) | (g.Z < 7) | (g.Z >= D - 7)
    front_gap = (g.X >= 17) & (g.X < 35) & (g.Z < 9)
    # hay clumps (1 voxel proud) only in the edge band, away from the gate gap
    cl = noise.value2d(W, D, 3.0, g.seed + 2, octaves=1)[:, None, :]
    clump = edge & ~front_gap & (cl > 0.62) & (g.Y == 1)
    g.fill(clump, "path")
    g.paint(g.is_("path") & (g.Y == 1) & (r > 0.6), "path.light")
    # troughs: water on top, planks around
    def trough(x0, z0, x1, z1):
        g.box(x0, 0, z0, x1, 2, z1, "wood")
        g.box(x0 + 1, 1, z0 + 1, x1 - 1, 2, z1 - 1, None)
        g.box(x0 + 1, 1, z0 + 1, x1 - 1, 2, z1 - 1, "water")
        g.paint(region(g, x0, 0, z0, x1, 2, z1) & g.is_("wood"), "wood")
        boards_y(g, region(g, x0, 0, z0, x1, 2, z1) & g.is_("wood"), width=1, seed=x0, grain=0.0)
        g.paint(region(g, x0, 1, z0, x1, 2, z1) & g.is_("wood"), "wood.light")
    trough(8, W - 4, 20, W - 1)
    trough(32, W - 4, 44, W - 1)
    trough(1, 20, 4, 32)
    trough(W - 4, 20, W - 1, 32)
    # feed bowls
    for (bx, bz) in ((2, 10), (W - 6, 10), (2, W - 14), (W - 6, W - 14)):
        g.chamfer_box(bx, 0, bz, bx + 4, 2, bz + 4, "stone", corner=1)
        g.box(bx + 1, 1, bz + 1, bx + 3, 2, bz + 3, "leaf_alt")
        g.paint(region(g, bx + 1, 1, bz + 1, bx + 3, 2, bz + 3), "leaf_alt")
