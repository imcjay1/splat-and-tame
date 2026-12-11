"""Cliff-edge railing kit. Same lattice as the fences: 8 stud slot (16 voxels), post (4 x 4 voxels) at the -X end of
the slot, run to +X; pieces travel post-first, close an open end with O_RailingPost, corners turn onto +Z.
Height 3.5 studs (7 voxels). A = timber with rope-wrapped posts and a rope sag rail, B = stone balustrade."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

SLOT, HT = 16, 7


def size_for(kind):
    return (SLOT, HT + 1, SLOT if kind == "Corner" else 4)


def post(g, B, x0=0, z0=0):
    if B:
        g.box(x0, 0, z0, x0 + 4, 6, z0 + 4, "stone")
        g.chamfer_box(x0 - 0, 6, z0, x0 + 4, 7, z0 + 4, "stone.light", corner=1)
        g.box(x0 + 1, 7, z0 + 1, x0 + 3, 8, z0 + 3, "stone.light")
        m = region(g, x0, 0, z0, x0 + 4, 6, z0 + 4)
        ashlar(g, m & g.is_("stone"), course=2, lens=(4, 3), seed=x0 + z0 + 5, joint_chance=0.5)
        g.paint(region(g, x0, 0, z0, x0 + 4, 1, z0 + 4), "stone.shade")
        g.paint(region(g, x0 + 1, 7, z0 + 1, x0 + 3, 8, z0 + 3), "accent")
    else:
        g.box(x0, 0, z0, x0 + 4, 7, z0 + 4, "wood")
        g.chamfer_box(x0, 7, z0, x0 + 4, 8, z0 + 4, "wood.light", corner=1)
        m = region(g, x0, 0, z0, x0 + 4, 7, z0 + 4)
        boards_x(g, m, width=1, roles=("wood", "wood", "wood.shade", "wood.light"), seed=x0 + z0 + 9, grain=0.0)
        g.paint(m & ((g.Y == 4) | (g.Y == 5)), "cloth")                         # rope wrap
        g.paint(m & (g.Y == 4) & ((g.X + g.Z) % 2 == 0), "cloth.shade")
        g.paint(m & (g.Y == 0), "wood.shade")


def run(g, B, x0, x1, z, along="x"):
    def bx(a0, a1, y0, y1, w, role):
        if along == "x":
            g.box(a0, y0, z, a1, y1, z + w, role)
        else:
            g.box(z, y0, a0, z + w, y1, a1, role)
    def rg(a0, a1, y0, y1, w):
        return region(g, a0, y0, z, a1, y1, z + w) if along == "x" else region(g, z, y0, a0, z + w, y1, a1)
    if B:
        bx(x0, x1, 0, 2, 4, "stone")                                            # plinth
        bx(x0, x1, 5, 7, 4, "stone.light")                                      # coping
        for a in range(x0 + 1, x1 - 1, 4):
            bx(a, a + 2, 2, 5, 2, "stone")                                      # balusters
        m = rg(x0, x1, 0, 2, 4)
        ashlar(g, m & g.is_("stone"), course=2, lens=(5, 4), seed=x0 + z + 2, joint_chance=0.5)
        g.paint(rg(x0, x1, 2, 5, 2) & g.is_("stone"), "stone.light")
        g.paint(rg(x0, x1, 0, 1, 4), "stone.shade")
        g.paint(rg(x0, x1, 5, 7, 4) & ((g.X if along == "x" else g.Z) % 5 == 0), "stone")
    else:
        off = 1
        bx(x0, x1, 5, 7, 2, "wood") if along == "x" else None
        if along == "z":
            g.box(z + off, 5, x0, z + off + 2, 7, x1, "wood")
        else:
            g.box(x0, 5, z + off, x1, 7, z + off + 2, "wood")
        mm = region(g, x0, 5, z + off, x1, 7, z + off + 2) if along == "x" else region(g, z + off, 5, x0, z + off + 2, 7, x1)
        g.paint(mm & (g.Y == 5), "wood.shade")
        g.paint(mm & (g.Y == 6), "wood.light")
        # sagging rope rail
        n = x1 - x0
        for i in range(n):
            sag = int(round(2.0 * np.sin(np.pi * (i + 0.5) / n)))
            y = 3 - sag + 1
            if along == "x":
                g.box(x0 + i, y, z + off, x0 + i + 1, y + 1, z + off + 1, "cloth" if i % 2 else "cloth.shade")
            else:
                g.box(z + off, y, x0 + i, z + off + 1, y + 1, x0 + i + 1, "cloth" if i % 2 else "cloth.shade")


def build(g, ctx, kind, B):
    post(g, B, 0, 0)
    if kind == "Run":
        run(g, B, 4, SLOT, 0)
    elif kind == "Corner":
        run(g, B, 4, SLOT, 0)
        run(g, B, 4, SLOT, 0, along="z")
        # second post slot corner already the first post; far ends are open for the neighbours
