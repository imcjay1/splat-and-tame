"""O_Pier_8 / O_PierEnd / O_PierStart: modular dock for the hub's sky edge. Segments are 8 studs long (16 voxels) x 6 wide,
deck top 2 studs up. Place head to tail along +X: O_PierStart (stone footing meeting the island edge) at x = 0, any number
of O_Pier_8, then O_PierEnd (lantern posts, mooring bollards and a coiled rope) at the far end. Each segment carries half
a post-pair at its -X end so neighbours join cleanly. Variants A (timber) and B (timber with a painted trim, awning stripes
on the end).  Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

KINDS = {"Seg": "Seg", "End": "End", "Start": "Start"}


def size_for(k):
    return (16, 17, 12)


def deck(g, x0, x1, B):
    g.box(x0, 2, 0, x1, 4, 12, "wood")
    boards_x(g, g.is_("wood") & (g.X >= x0) & (g.X < x1) & (g.Y >= 2), width=2, seed=x0 + 3, grain=0.05)
    g.paint(region(g, x0, 2, 0, x1, 3, 12), "wood.shade")
    # underside beams
    for x in range(x0 + 2, x1, 8):
        g.box(x, 0, 1, x + 2, 2, 11, "bark")
    g.box(x0, 0, 0, x1, 2, 1, "bark") if False else None
    g.paint(region(g, x0, 3, 0, x1, 4, 1) | region(g, x0, 3, 11, x1, 4, 12), "wood.light")


def rail(g, x0, x1, B):
    for z in (0, 10):
        g.box(x0, 8, z, x1, 10, z + 2, "wood.light" if not B else "trim")
        g.box(x0, 5, z, x1, 6, z + 2, "wood")
    g.paint(region(g, x0, 8, 0, x1, 10, 12) & ((g.X // 4) % 2 == 0) & g.is_("trim"), "accent") if B else None


def build_k(g, ctx, k, B):
    W, Hh, D = g.shape
    if k == "Start":
        g.chamfer_box(0, 0, 0, 8, 4, 12, "stone", corner=1)
        ashlar(g, g.is_("stone"), course=2, lens=(4, 5), seed=5, joint_chance=0.5)
        deck(g, 8, W, B)
    else:
        deck(g, 0, W, B)
    # posts: half post at the -X end (2 wide), full 4 on both sides
    for z in (0, 10):
        g.box(0, 4, z, 2, 11, z + 2, "wood")
        g.box(0, 11, z, 2, 12, z + 2, "wood.light")
    rail(g, 0, W, B) if k != "End" else rail(g, 0, W - 2, B)
    if k == "End":
        for z in (0, 10):
            g.box(W - 2, 4, z, W, 11, z + 2, "wood")
            g.box(W - 2, 11, z, W, 12, z + 2, "wood.light")
            lantern(g, W - 2, 12, z, size=2)
        # bollards and a coil of rope at the end
        for z in (3, 7):
            g.box(W - 5, 4, z, W - 2, 7, z + 2, "bark")
            g.box(W - 5, 7, z, W - 2, 8, z + 2, "metal")
        g.cylinder(W - 9, 6, 2.6, 4, 6, "cloth")
        g.cylinder(W - 9, 6, 1.0, 4, 6, None)
        g.paint(g.is_("cloth") & (g.Y == 5), "cloth.shade")
        # cleat and a lamp pennant
        g.box(W - 2, 4, 5, W, 12, 7, "bark") if False else None
        # crate stack
        g.box(3, 4, 1, 7, 8, 5, "wood.light")
        g.paint(region(g, 3, 4, 1, 7, 8, 5), "wood.light")
        g.paint(region(g, 3, 4, 1, 7, 8, 5) & ((g.X == 3) | (g.Z == 1) | (g.Y == 7)), "bark")
    if k == "Seg":
        g.box(W // 2 - 1, 4, 1, W // 2 + 1, 5, 2, "metal") if False else None
        # lamp every segment: small hanging lantern on the +z rail post
        lantern(g, 0, 12, 10, size=2)
