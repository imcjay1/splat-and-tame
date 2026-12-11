"""Shared builder for B_Bridge_16 (modular segment) and B_Bridge_End. Bridges run along X; deck top is y = 4 voxels
(2 studs, the height of GrassTile and PathTile ground), 16 voxels (8 studs) wide, segments 32 voxels (16 studs) long.
Joints: every segment owns a HALF post (2 x 4 voxels) at both ends, so two neighbours (or a segment and an End) make
one whole 4 x 4 voxel post exactly on the joint, and nothing doubles. Anchor = centre of the footprint at the deck's
underside (y = 0); front is -Z. Kinds: A plank deck + rope rails, B stone slab + parapets, C rope bridge.
End pieces have their MOUTH on the +X face (it joins a segment's -X face); rotate 180 for the far end of a bridge."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

L, WID, DECK = 32, 16, 4


def rope(g, x0, x1, y0, y1, z0, z1, along="x"):
    g.box(x0, y0, z0, x1, y1, z1, "path")
    m = region(g, x0, y0, z0, x1, y1, z1)
    tw = (g.X // 2 + g.Y) if along == "x" else (g.Y + g.Z // 2)
    g.paint(m & (tw % 2 == 1), "path.shade")
    g.paint(m & (g.Y == y1 - 1) & (tw % 2 == 0), "trim")


def planks_across(g, x0, x1, y0, y1, z0, z1, board=3, seed=0):
    """Deck boards running across the bridge (along Z), `board` voxels wide along X, with a dark seam voxel, tone per
    board, nail heads near both edges."""
    g.box(x0, y0, z0, x1, y1, z1, "wood")
    m = region(g, x0, y0, z0, x1, y1, z1)
    b = (g.X - x0) // board
    r = H(g, b, 0, 0, 91 + seed)
    g.paint(m & (r < 0.28), "wood.light")
    g.paint(m & (r > 0.72), "wood.shade")
    g.paint(m & ((g.X - x0) % board == 0), "wood.shade")
    g.paint(m & (g.Y == y1 - 1) & ((g.X - x0) % board == 1) & ((g.Z == z0 + 1) | (g.Z == z1 - 2)), "metal")
    g.paint(m & (g.Y == y1 - 1) & ((g.X - x0) % board == 2) & (r < 0.4) & (g.Z % 5 == 0), "wood.light")


def half_post(g, x0, z0, top=12, stone=False):
    g.box(x0, DECK, z0, x0 + 2, top - 1, z0 + 4, "stone" if stone else "wood")
    g.box(x0, top - 1, z0, x0 + 2, top, z0 + 4, "stone.light" if stone else "wood.light")
    m = region(g, x0, DECK, z0, x0 + 2, top, z0 + 4)
    if stone:
        ashlar(g, m & ~g.is_("stone.light"), course=2, lens=(3, 4), seed=3, joint_chance=0.5)
    else:
        boards_x(g, m & ~g.is_("wood.light"), width=1, seed=4, grain=0.0)
        g.paint(m & (g.Y == DECK), "wood.shade")


def segment(g, kind):
    W, Hh, D = g.shape
    if kind == "A":
        # stringers and cross beams under a plank deck; rope rails on four-voxel posts
        for z0 in (1, 11):
            beam(g, 0, 0, z0, L, 2, z0 + 4, "bark", "bark")
        for x0 in (7, 23):
            beam(g, x0, 0, 5, x0 + 3, 2, 11, "bark", "bark")
        planks_across(g, 0, L, 2, DECK, 0, D)
        for z0 in (0, 12):
            for x0 in (0, L - 2):
                half_post(g, x0, z0)
            rope(g, 2, L - 2, 8, 10, z0 + 1, z0 + 3)
            rope(g, 2, L - 2, 5, 6, z0 + 1, z0 + 3)
            # short hangers between the ropes: one voxel wide, painted like rope
            for x in range(8, L - 6, 8):
                g.box(x, 6, z0 + 1, x + 1, 8, z0 + 3, "path.shade")
    elif kind == "B":
        # stone slab with a narrower lower course, cobbled top, parapet walls and chunky piers at the joints
        g.chamfer_box(0, 2, 0, L, DECK, D, "stone", corner=1)
        g.box(0, 0, 2, L, 2, D - 2, "stone")
        # shallow stepped arches cut under the slab between the piers
        for z0 in (2,):
            for ax in (4, 20):
                for i, hw in enumerate((5, 5, 4, 3)):
                    c = ax + 4
                    g.box(c - hw, i * 1 - 0, 2, c + hw, i + 1, D - 2, None) if i < 2 else None
        for z0 in (0, 12):
            g.box(2, DECK, z0, L - 2, 9, z0 + 4, "stone")
            g.box(2, 9, z0 - 0, L - 2, 10, z0 + 4, "stone.light")                    # coping
            for x0 in (0, L - 2):
                half_post(g, x0, z0, top=13, stone=True)
        st = g.is_any("stone", "stone.light")
        ashlar(g, st & (g.Y < 9) & (g.Y >= 0), course=2, lens=(5, 7, 6), seed=5, joint_chance=0.45)
        # cobbled walkway: paint top surface in staggered stones
        top = region(g, 4, DECK - 1, 4, L - 4, DECK, D - 4) & g.is_("stone")
        jn = cobbles(g, top, roles=("stone", "stone.light", "stone", "stone.shade"), cell=3, seed=2)
        g.paint(top & jn, "stone.shade")
        moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 4), role="grass", chance=0.18, seed=7)
    else:
        # rope bridge: thin planks with gaps between two heavy edge ropes, sagging hand ropes, hanger ropes
        for z0 in (2, 12):
            rope(g, 0, L, 2, 4, z0, z0 + 2)
        for x in range(1, L, 4):
            g.box(x, 3, 2, x + 3, DECK, D - 2, "wood")
        pk = g.is_("wood")
        r = H(g, (g.X) // 4, 0, 0, 95)
        g.paint(pk & (r < 0.3), "wood.light")
        g.paint(pk & (r > 0.7), "wood.shade")
        g.paint(pk & (g.Z % 6 == 4) & (g.Y == 3), "metal")
        for z0 in (0, 12):
            for x0 in (0, L - 2):
                half_post(g, x0, z0, top=12)
            # hand rope sags between posts
            for x in range(2, L - 2):
                t = (x + 0.5 - L / 2) / (L / 2 - 2)
                y = 9 - int(round(2.2 * (1 - t * t)))
                g.box(x, y, z0 + 1, x + 1, y + 2, z0 + 3, "path")
                if x % 2 == 1:
                    g.set(x, y, z0 + 1, "path.shade")
                    g.set(x, y, z0 + 2, "path.shade")
                if (x - 2) % 4 == 2:                                                  # hanger down to the edge rope
                    g.box(x, 4, z0 + 1, x + 1, y, z0 + 2, "path.shade")
    return


def end(g, kind):
    """Landing at the bridge head: paved apron at deck height, two heavy gateposts with lanterns, then the first
    metres of deck matching the segment (so the joint at x = 32 is identical to a segment's)."""
    W, Hh, D = g.shape
    # stone apron / abutment block: flush with the deck top
    g.chamfer_box(0, 0, 0, 14, DECK, D, "stone", corner=1, bottom=1)
    g.box(14, 0, 1, 18, 2, D - 1, "stone")
    ashlar(g, g.is_("stone"), course=2, lens=(5, 7, 6), seed=6, joint_chance=0.5)
    top = region(g, 0, DECK - 1, 0, 14, DECK, D) & g.is_("stone")
    jn = cobbles(g, top, roles=("stone", "stone.light", "stone", "stone.shade"), cell=3, seed=1)
    g.paint(top & jn, "stone.shade")
    # gateposts with lantern
    for z0 in (0, 12):
        g.chamfer_box(6, DECK, z0, 10, DECK + 3, z0 + 4, "stone.light", corner=1)
        g.chamfer_box(6, DECK + 3, z0, 10, DECK + 8, z0 + 4, "stone", corner=1)
        g.chamfer_box(5, DECK + 8, z0 - 1, 11, DECK + 9, z0 + 5, "stone.light", corner=1)
        lantern(g, 7, DECK + 10, z0 + 1, size=2)
        g.box(7, DECK + 9, z0 + 1, 9, DECK + 10, z0 + 3, "metal")
        pm = region(g, 6, DECK, z0, 10, DECK + 8, z0 + 4) & g.is_("stone")
        ashlar(g, pm, course=2, lens=(3, 4), seed=7 + z0, joint_chance=0.5)
    if kind == "A":
        planks_across(g, 18, L, 2, DECK, 0, D)
        for z0 in (1, 11):
            beam(g, 16, 0, z0, L, 2, z0 + 4, "bark", "bark")
        for z0 in (0, 12):
            half_post(g, L - 2, z0)
            rope(g, 10, L - 2, 8, 10, z0 + 1, z0 + 3)
            rope(g, 10, L - 2, 5, 6, z0 + 1, z0 + 3)
    elif kind == "B":
        g.chamfer_box(18, 2, 0, L, DECK, D, "stone", corner=0)
        g.box(18, 0, 2, L, 2, D - 2, "stone")
        for z0 in (0, 12):
            g.box(10, DECK, z0, L - 2, 9, z0 + 4, "stone")
            g.box(10, 9, z0, L - 2, 10, z0 + 4, "stone.light")
            half_post(g, L - 2, z0, top=13, stone=True)
        ashlar(g, g.is_any("stone", "stone.light") & (g.Y < 9), course=2, lens=(5, 7, 6), seed=6, joint_chance=0.45)
        top = region(g, 14, DECK - 1, 4, L, DECK, D - 4) & g.is_("stone")
        jn = cobbles(g, top, roles=("stone", "stone.light", "stone", "stone.shade"), cell=3, seed=2)
        g.paint(top & jn, "stone.shade")
        for z0 in (0, 12):
            g.paint(region(g, 6, DECK, z0, 10, DECK + 8, z0 + 4) & g.is_("stone"), "stone")
    else:
        for z0 in (2, 12):
            rope(g, 14, L, 2, 4, z0, z0 + 2)
        for x in range(17, L, 4):
            g.box(x, 3, 2, x + 3, DECK, D - 2, "wood")
        pk = g.is_("wood")
        r = H(g, g.X // 4, 0, 0, 95)
        g.paint(pk & (r < 0.3), "wood.light")
        g.paint(pk & (r > 0.7), "wood.shade")
        for z0 in (0, 12):
            half_post(g, L - 2, z0, top=12)
            for x in range(10, L - 2):
                t = (x + 0.5 - 10) / (L - 12)
                y = 9 - int(round(2.0 * t * t * 0))   # level run into the sag of the next segment
                g.box(x, 9, z0 + 1, x + 1, 11, z0 + 3, "path")
                if x % 2 == 1:
                    g.set(x, 9, z0 + 1, "path.shade")
                    g.set(x, 9, z0 + 2, "path.shade")
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 4), role="grass", chance=0.2, seed=9)
