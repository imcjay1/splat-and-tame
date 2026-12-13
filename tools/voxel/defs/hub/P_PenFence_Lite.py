"""P_PenFence_A_Lite: the cheap pen fence for 8 plots: same 28 x 28 stud ring, 8 stud front gap and gate lintel with a blank
sign plate (flush with z = 0, SurfaceGui Front) as P_PenFence_A, but plain boxes only: posts, one rail per side, no finials,
no lanterns (no Neon), flower boxes reduced to four painted planters. Under 600 tris. Anchor = pen centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_PenFence_A",
    "category": "fence",
    "tags": ["pen", "fence", "plot"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (56, 22, 56),
    "budget": 600,
    "variants": {"Lite": {}},
    "sockets": {"gateGapFront": {"widthStuds": 8, "centreX": 0},
                "plateFront": {"face": "Front", "sizeStuds": [7, 2.2], "centreStuds": [0, 8.25, -14],
                               "note": "gate lintel sign plate (2.5 studs tall), flush with the front bounding face; "
                                       "the plot sign SurfaceGui (BoardText.SOCKETS.plot)"}},
}


def build(g, ctx):
    S = 56
    def post(x, z, h=8):
        g.box(x, 0, z, x + 4, h, z + 4, "wood")
        g.paint(region(g, x, h - 1, z, x + 4, h, z + 4), "wood.light")
        g.paint(region(g, x, 0, z, x + 4, 1, z + 4), "wood.shade")
        g.box(x + 1, h, z + 1, x + 3, h + 1, z + 3, "wood.light")
    for (x, z) in ((0, 0), (52, 0), (0, 52), (52, 52), (0, 26), (52, 26), (26, 52)):
        post(x, z)
    # rails: one 2 x 3 rail per run
    def rail_x(a, b, z):
        for y0 in (2, 5):
            g.box(a, y0, z + 1, b, y0 + 2, z + 3, "wood")
            g.paint(region(g, a, y0 + 1, z + 1, b, y0 + 2, z + 3), "wood.light")
    def rail_z(a, b, x):
        for y0 in (2, 5):
            g.box(x + 1, y0, a, x + 3, y0 + 2, b, "wood")
            g.paint(region(g, x + 1, y0 + 1, a, x + 3, y0 + 2, b), "wood.light")
    rail_x(4, 16, 0); rail_x(40, 52, 0)
    rail_x(4, 26, 52); rail_x(30, 52, 52)
    rail_z(4, 26, 0); rail_z(30, 52, 0)
    rail_z(4, 26, 52); rail_z(30, 52, 52)
    # gate
    for p in (16, 36):
        g.box(p, 0, 0, p + 4, 14, 4, "wood")
    g.paint(region(g, 16, 0, 0, 20, 1, 4) | region(g, 36, 0, 0, 40, 1, 4), "wood.shade")
    g.box(16, 14, 0, 40, 19, 4, "bark")
    g.box(21, 14, 0, 35, 19, 1, "trim")
    g.paint(region(g, 20, 14, 0, 36, 19, 1) & ~region(g, 21, 14, 0, 35, 19, 1), "bark.light")
    for (x, y) in ((20, 15), (35, 15), (20, 17), (35, 17)):                 # rivets on the side frame, clear of the text
        g.set(x, y, 0, "gold")
    # planters, painted tops (no extra tris beyond the box)
    for (x0, z0, x1, z1) in ((6, 5, 15, 8), (41, 5, 50, 8), (22, 48, 34, 51), (5, 12, 8, 22)):
        g.box(x0, 0, z0, x1, 3, z1, "wood")
        g.paint(region(g, x0, 2, z0, x1, 3, z1), "leaf")
        r = H(g, g.X, g.Y, g.Z, 71)
        g.paint(region(g, x0, 2, z0, x1, 3, z1) & (r > 0.55), "flower_a")
        g.paint(region(g, x0, 2, z0, x1, 3, z1) & (r < 0.2), "flower_b")
