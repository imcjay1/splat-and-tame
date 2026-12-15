"""P_PenFence_Duo_A: the plot pen fence for pass 9 (world/hub9), 28 x 28 studs, two gates: the front (-Z) gate with the
lintel sign plate (the plot sign SurfaceGui, same plate as P_PenFence_A so BoardText.SOCKETS.plot fits) faces away
from the spawn pad, toward the plaza and the passers-by, and the open back (+Z) gate (two short gateposts with gold
caps and flower pots, nothing overhead, so the first view from the pad is clear) faces the pad: a player walks from the
spawn straight through the pen, among their creatures, and out under the sign. Posts, two rails, planters along the sides, no Neon.
Colliders are slabs in hub.py (both gate gaps left open). Anchor = pen centre at ground level."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_PenFence_Duo",
    "category": "fence",
    "tags": ["pen", "fence", "plot"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (56, 22, 56),
    "budget": 750,
    "variants": {"A": {}},
    "sockets": {"gateGapFront": {"widthStuds": 8, "centreX": 0}, "gateGapBack": {"widthStuds": 8, "centreX": 0},
                "plateFront": {"face": "Front", "sizeStuds": [7, 2.2], "centreStuds": [0, 8.25, -14],
                               "note": "gate lintel sign plate, flush with the front bounding face (BoardText.SOCKETS.plot)"}},
}


def build(g, ctx):
    S = 56

    def post(x, z, h=8):
        g.box(x, 0, z, x + 4, h, z + 4, "wood")
        g.paint(region(g, x, h - 1, z, x + 4, h, z + 4), "wood.light")
        g.paint(region(g, x, 0, z, x + 4, 1, z + 4), "wood.shade")
        g.box(x + 1, h, z + 1, x + 3, h + 1, z + 3, "cloth2")          # gold cap: the Kaizen trim on every post

    for (x, z) in ((0, 0), (52, 0), (0, 52), (52, 52), (0, 26), (52, 26)):
        post(x, z)

    def rail_x(a, b, z):
        for y0 in (2, 5):
            g.box(a, y0, z + 1, b, y0 + 2, z + 3, "wood")
            g.paint(region(g, a, y0 + 1, z + 1, b, y0 + 2, z + 3), "wood.light")

    def rail_z(a, b, x):
        for y0 in (2, 5):
            g.box(x + 1, y0, a, x + 3, y0 + 2, b, "wood")
            g.paint(region(g, x + 1, y0 + 1, a, x + 3, y0 + 2, b), "wood.light")
    for z in (0, 52):
        rail_x(4, 16, z)
        rail_x(40, 52, z)
    for x in (0, 52):
        rail_z(4, 26, x)
        rail_z(30, 52, x)
    # front gate: tall gateposts, lintel with the sign plate (flush z = 0)
    for p in (16, 36):
        g.box(p, 0, 0, p + 4, 14, 4, "wood")
        g.paint(region(g, p, 0, 0, p + 4, 1, 4), "wood.shade")
    g.box(16, 14, 0, 40, 19, 4, "bark")
    g.box(21, 14, 0, 35, 19, 1, "trim")
    g.paint(region(g, 20, 14, 0, 36, 19, 1) & ~region(g, 21, 14, 0, 35, 19, 1), "bark.light")
    g.box(16, 19, 1, 40, 20, 3, "accent2")                                   # blue ridge on the lintel
    for (x, y) in ((20, 15), (35, 15), (20, 17), (35, 17)):
        g.set(x, y, 0, "gold")
    # back gate: short gateposts with gold caps and a flower pot on each, nothing overhead
    for p in (16, 36):
        g.box(p, 0, 52, p + 4, 10, 56, "wood")
        g.paint(region(g, p, 0, 52, p + 4, 1, 56), "wood.shade")
        g.box(p, 10, 52, p + 4, 11, 56, "cloth2")
        g.box(p + 1, 11, 53, p + 3, 12, 55, "leaf")
        g.set(p + 1, 12, 53, "flower_a")
        g.set(p + 2, 12, 54, "flower_b")
    # planters along the inside of the side rails, painted tops
    for (x0, z0, x1, z1) in ((5, 8, 8, 22), (5, 34, 8, 48), (48, 8, 51, 22), (48, 34, 51, 48)):
        g.box(x0, 0, z0, x1, 3, z1, "wood")
        g.paint(region(g, x0, 2, z0, x1, 3, z1), "leaf")
        rr = H(g, g.X, g.Y, g.Z, 71)
        g.paint(region(g, x0, 2, z0, x1, 3, z1) & (rr > 0.55), "flower_a")
        g.paint(region(g, x0, 2, z0, x1, 3, z1) & (rr < 0.2), "cloth2")
