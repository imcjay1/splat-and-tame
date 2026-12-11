"""O_OutpostHut_A: outpost hut (12 x 12 x 14 studs). Stone plinth, vertical plank walls with dark corner posts, a
recessed plank door with a gold knob and a lantern (Neon core), shuttered side windows, a flower box, a shingled gable
roof with overhang and ridge cap, a stone chimney and a log pile. Front (door) faces -Z. Anchor = bottom centre.
Upgrade stands stand in front of it; its footprint is 9 x 9 studs of walls on a 10.5 stud plinth."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_OutpostHut",
    "category": "building",
    "tags": ["building", "outpost", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (24, 28, 24),
    "budget": 3500,
    "variants": {"A": {}},
    "sockets": {"door": {"faceStuds": "-Z", "widthStuds": 3, "heightStuds": 4.5}, "standsInFront": True},
}


def build(g, ctx):
    W, Hh, D = g.shape
    x0, x1, z0, z1 = 4, 20, 4, 20
    wall_top = 13
    # plinth with a front step
    g.chamfer_box(x0 - 1, 0, z0 - 1, x1 + 1, 2, z1 + 1, "stone", corner=1)
    g.box(W // 2 - 4, 0, z0 - 3, W // 2 + 4, 1, z0 - 1, "stone")
    # walls
    g.box(x0, 2, z0, x1, wall_top, z1, "wood")
    walls = g.is_("wood")
    boards_x(g, walls, width=2, seed=1, grain=0.1)
    g.paint(walls & (g.Y == 2), "bark")
    for cx_ in (x0, x1 - 2):
        for cz_ in (z0, z1 - 2):
            g.box(cx_, 2, cz_, cx_ + 2, wall_top, cz_ + 2, "bark")
    g.box(x0, wall_top - 1, z0, x1, wall_top, z1, "bark")
    # door
    dc = W // 2
    g.box(dc - 3, 2, z0, dc + 3, 11, z0 + 1, None)
    g.box(dc - 2, 11, z0, dc + 2, 12, z0 + 1, None)
    door = (g.X >= dc - 3) & (g.X < dc + 3) & (g.Y >= 2) & (g.Y < 11) & (g.Z == z0 + 1)
    g.paint(door, "roof.shade")
    boards_x(g, door & g.is_("roof.shade"), width=2, roles=("roof.shade", "bark", "roof.shade"), seed=3)
    g.set(dc + 2, 6, z0, "gold")
    for x in (dc - 4, dc + 3):
        g.box(x, 2, z0 - 1, x + 1, 12, z0, "bark")
    g.box(dc - 4, 12, z0 - 1, dc + 4, 13, z0, "bark")
    g.box(dc - 3, 11, z0 - 1, dc + 3, 12, z0, None)
    # windows: left of the door on the front, and both side walls; shutters, sills, heads
    def window(wx, wy, wz, w, h, side):
        if side == "front":
            g.box(wx, wy, z0, wx + w, wy + h, z0 + 1, "window")
            g.box(wx + w // 2, wy, z0, wx + w // 2 + 1, wy + h, z0 + 1, "window.light")
            g.box(wx - 1, wy - 1, z0 - 1, wx + w + 1, wy, z0, "bark")
            g.box(wx - 1, wy + h, z0 - 1, wx + w + 1, wy + h + 1, z0, "bark")
            g.box(wx - 2, wy, z0 - 1, wx - 1, wy + h, z0, "cloth")
            g.box(wx + w + 1, wy, z0 - 1, wx + w + 2, wy + h, z0, "cloth")
        else:
            xx = x0 if side == "left" else x1 - 1
            ox = xx - 1 if side == "left" else xx + 1
            g.box(xx, wy, wz, xx + 1, wy + h, wz + w, "window")
            g.box(xx, wy, wz + w // 2, xx + 1, wy + h, wz + w // 2 + 1, "window.light")
            g.box(ox, wy - 1, wz - 1, ox + 1, wy, wz + w + 1, "bark")
            g.box(ox, wy + h, wz - 1, ox + 1, wy + h + 1, wz + w + 1, "bark")
            g.box(ox, wy, wz - 2, ox + 1, wy + h, wz - 1, "cloth")
            g.box(ox, wy, wz + w + 1, ox + 1, wy + h, wz + w + 2, "cloth")
    window(6, 7, 0, 2, 4, "front")
    window(0, 6, 9, 5, 4, "left")
    window(0, 6, 9, 5, 4, "right")
    # flower box under the front window, with blooms
    g.box(5, 4, z0 - 2, 9, 6, z0, "bark")
    g.box(5, 6, z0 - 2, 9, 7, z0, "leaf")
    r = H(g, g.X, g.Z, 0, 71)
    g.paint(region(g, 5, 6, z0 - 2, 9, 7, z0) & (r < 0.5), "flower_a")
    g.paint(region(g, 5, 6, z0 - 2, 9, 7, z0) & (r > 0.75), "flower_b")
    # lantern by the door
    g.box(dc + 4, 11, z0 - 3, dc + 5, 12, z0 - 0, "metal")
    lantern(g, dc + 4, 8, z0 - 3, size=2)
    g.box(dc + 4, 11, z0 - 1, dc + 6, 12, z0, "metal")
    # roof
    rz0, rz1 = z0 - 3, z1 + 3
    ridge = gable_roof_x(g, x0 - 2, x1 + 2, rz0, rz1, wall_top, over=2, thick=2, wall_role="wood")
    roof = g.is_("roof")
    shingles(g, roof, wall_top, tile=3, rows=2, seed=1)
    g.paint(roof & (g.Y == wall_top), "roof.shade")
    ridge_y = int(np.max(np.where(roof)[1]))
    g.box(x0 - 3, ridge_y + 1, D // 2 - 1, x1 + 3, ridge_y + 2, D // 2 + 1, "trim")
    gab = g.is_("wood") & (g.Y >= wall_top)
    boards_y(g, gab, width=1, seed=6)
    # chimney through the back slope
    chx, chz = x1 - 6, z1 - 6
    g.box(chx, wall_top, chz, chx + 4, ridge_y + 3, chz + 4, "stone")
    g.box(chx - 1, ridge_y + 2, chz - 1, chx + 5, ridge_y + 3, chz + 5, "stone.light")
    g.box(chx + 1, ridge_y + 2, chz + 1, chx + 3, ridge_y + 3, chz + 3, None)
    ch = region(g, chx - 1, wall_top, chz - 1, chx + 5, ridge_y + 3, chz + 5) & g.is_any("stone", "stone.light")
    ashlar(g, ch & (g.Y < ridge_y + 2), course=2, lens=(2, 3), seed=4)
    # plinth masonry
    ashlar(g, region(g, 0, 0, 0, W, 2, D) & g.is_("stone"), course=1, lens=(3, 4, 5), seed=5, joint_chance=0.3)
    # log pile against the right wall
    for i, (zz, yy) in enumerate(((7, 2), (10, 2), (13, 2), (8, 4), (11, 4), (9, 6))):
        g.box(x1 + 1, yy, zz, x1 + 3, yy + 2, zz + 2, "bark")
        g.paint(region(g, x1 + 2, yy, zz, x1 + 3, yy + 2, zz + 2), "wood.light")
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 2), role="grass", chance=0.25, seed=3)
