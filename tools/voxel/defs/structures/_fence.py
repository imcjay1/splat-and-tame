"""Shared builder for F_Fence_8 / F_FencePost / F_FenceCorner / F_FenceGate.
Lattice: one 8-stud slot per piece (16 voxels). Posts are 4 x 4 voxels (2 studs), at the slot's -X end, so the post
centre and the rail centre line sit on whole studs and every anchor snaps to 1 stud. Rails run to +X (12 voxels).
Chaining: pieces always travel with their post FIRST, so a fence is built by placing runs head to tail, each rotated so
its local +X points along the direction of travel, and closing an open end with an F_FencePost in the next slot. A closed
loop needs no closing post: the last rails end in the first post. Fence height 4 studs (posts 4.5, finials 5)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

SLOT = 16


def size_for(kind):
    return (SLOT, 10 if kind == "Post_B" else 9, SLOT if kind.startswith("Corner") else 4)


def post(g, x0=0, z0=0, fin=False):
    g.box(x0, 0, z0, x0 + 4, 8, z0 + 4, "wood")
    g.chamfer_box(x0, 8, z0, x0 + 4, 9, z0 + 4, "wood.light", corner=1)               # chamfered cap, lit
    m = region(g, x0, 0, z0, x0 + 4, 8, z0 + 4)
    boards_x(g, m, width=1, roles=("wood", "wood", "wood.shade", "wood.light"), seed=z0 + x0 + 3, grain=0.0)
    g.paint(m & (g.Y == 0), "wood.shade")
    g.paint(m & (g.Y == 7), "wood.light")
    # collar band where the rails land
    g.paint(m & ((g.Y == 4) | (g.Y == 5)) & ((g.X == x0) | (g.X == x0 + 3) | (g.Z == z0) | (g.Z == z0 + 3)),
            "wood.shade")
    if fin:                                                                            # acorn finial
        g.box(x0 + 1, 9, z0 + 1, x0 + 3, 10, z0 + 3, "wood")
        g.paint(region(g, x0 + 1, 9, z0 + 1, x0 + 3, 10, z0 + 3), "wood.light")
    moss(g, g.is_any("wood", "wood.shade") & (g.Y < 2), role="grass", chance=0.25, seed=x0 + z0)


def rails(g, x0, x1, z, along="x"):
    """Two rails, 2 voxels tall and 2 deep, from x0 to x1; tone per 6-voxel board, lit top edge, shadowed foot."""
    for y0 in (2, 5):
        if along == "x":
            g.box(x0, y0, z, x1, y0 + 2, z + 2, "wood")
            m = region(g, x0, y0, z, x1, y0 + 2, z + 2)
            bd = (g.X - x0) // 6
        else:
            g.box(z, y0, x0, z + 2, y0 + 2, x1, "wood")
            m = region(g, z, y0, x0, z + 2, y0 + 2, x1)
            bd = (g.Z - x0) // 6
        r = H(g, bd, y0, 0, 81)
        g.paint(m & (r < 0.35), "wood.light")
        g.paint(m & (r > 0.8), "wood.shade")
        g.paint(m & (g.Y == y0), "wood.shade")
        g.paint(m & (g.Y == y0 + 1) & (r > 0.5), "wood.light")


def pickets(g, x0, x1, z, tall=7, curve=0, along="x"):
    """Pickets 2 voxels wide, 1 deep, gaps of 1. Flat tops with a lit cap voxel; `curve` lifts the middle ones."""
    span = x1 - x0
    for xi in range(x0, x1 - 1, 3):
        h = tall
        if curve:
            c = (xi + 1 - (x0 + x1) / 2) / (span / 2)
            h = tall + int(round(curve * (1 - c * c)))
        if along == "x":
            g.box(xi, 0, z, xi + 2, h, z + 1, "wood")
            g.paint(region(g, xi, h - 1, z, xi + 2, h, z + 1), "wood.light")
            g.paint(region(g, xi, 0, z, xi + 2, 1, z + 1), "wood.shade")
            if (xi // 3) % 2:
                g.paint(region(g, xi, 1, z, xi + 1, h - 1, z + 1), "wood.shade")
        else:
            g.box(z, 0, xi, z + 1, h, xi + 2, "wood")
            g.paint(region(g, z, h - 1, xi, z + 1, h, xi + 2), "wood.light")
            g.paint(region(g, z, 0, xi, z + 1, 1, xi + 2), "wood.shade")
            if (xi // 3) % 2:
                g.paint(region(g, z, 1, xi, z + 1, h - 1, xi + 2), "wood.shade")


def build(g, ctx, k):
    kind, style = k.split("_")
    B = style == "B"
    if kind == "Post":
        post(g, 0, 0, fin=B)
        return
    if kind == "Run":
        if not B:
            rails(g, 4, SLOT, 1)
        else:
            for y0 in (2, 5):                                                        # backing rails behind the pickets
                g.box(4, y0, 2, SLOT, y0 + 1, 3, "wood.shade")
            pickets(g, 5, SLOT, 1)
    elif kind == "Corner":
        if not B:
            rails(g, 4, SLOT, 1)
            rails(g, 4, SLOT, 1, along="z")
        else:
            for y0 in (2, 5):
                g.box(4, y0, 2, SLOT, y0 + 1, 3, "wood.shade")
                g.box(2, y0, 4, 3, y0 + 1, SLOT, "wood.shade")
            pickets(g, 5, SLOT, 1)
            pickets(g, 5, SLOT, 1, along="z")
    elif kind == "Gate":
        if not B:                                                                   # frame, diagonal brace, latch
            rails(g, 4, SLOT, 1)
            for i in range(11):
                g.box(4 + i, 2 + i * 5 // 11, 1, 5 + i, 4 + i * 5 // 11, 3, "wood.shade")
            g.box(SLOT - 2, 3, 0, SLOT - 1, 6, 1, "metal")
            g.box(4, 2, 0, 6, 3, 1, "metal")
            g.box(4, 5, 0, 6, 6, 1, "metal")
        else:                                                                       # picket leaf with a swelling top line
            for y0 in (2, 5):
                g.box(4, y0, 2, SLOT, y0 + 1, 3, "wood.shade")
            pickets(g, 5, SLOT, 1, tall=7, curve=2)
            g.box(SLOT - 3, 3, 0, SLOT - 2, 5, 1, "metal")
            g.box(4, 2, 0, 6, 3, 1, "metal")
            g.box(4, 5, 0, 6, 6, 1, "metal")
    post(g, 0, 0, fin=B)
