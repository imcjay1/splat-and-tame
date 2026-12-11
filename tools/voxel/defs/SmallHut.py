"""Small hut: stone plinth, plank walls with dark corner posts, a recessed door on the front (-Z), shuttered
windows on the sides, a stepped gable roof with overhang and a ridge cap, a stone chimney and a lantern (Neon part)
by the door. About 18 x 20 x 16 studs. Anchor = bottom centre of the footprint."""
import numpy as np

META = {
    "name": "SmallHut",
    "category": "building",
    "tags": ["building", "landmark", "solid"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (36, 40, 32),
}


def build(g, ctx):
    W, H, D = g.shape
    # footprint of the walls (roof overhangs past it by 2)
    x0, x1, z0, z1 = 4, W - 4, 4, D - 4
    # plinth: 2 stepped stone layers and a front step
    g.chamfer_box(x0 - 1, 0, z0 - 1, x1 + 1, 2, z1 + 1, "stone", corner=1)
    g.box(W // 2 - 5, 0, z0 - 3, W // 2 + 5, 1, z0 - 1, "stone")
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    # walls: solid block, planks running vertically
    wall_top = 18
    g.box(x0, 2, z0, x1, wall_top, z1, "wood")
    walls = g.is_("wood")
    g.planks(walls, ("wood", "wood", "wood.light", "wood.shade"), width=2, axis="x")
    # sill band and corner posts
    g.paint(walls & (g.Y == 2), "bark")
    for cx_ in (x0, x1 - 2):
        for cz_ in (z0, z1 - 2):
            g.box(cx_, 2, cz_, cx_ + 2, wall_top, cz_ + 2, "bark")
    g.box(x0, wall_top - 1, z0, x1, wall_top, z1, "bark")  # top plate
    # door: recessed 2, arched top step, with plank door and a gold knob
    dc = W // 2
    g.box(dc - 4, 2, z0, dc + 4, 15, z0 + 2, None)
    g.box(dc - 3, 15, z0, dc + 3, 16, z0 + 2, None)
    door = (g.X >= dc - 4) & (g.X < dc + 4) & (g.Y >= 2) & (g.Y < 16) & (g.Z == z0 + 2)
    g.planks(door, ("roof.shade", "bark", "roof.shade"), width=2, axis="x", seed=3)
    g.set(dc + 2, 8, z0 + 1, "gold")
    # door frame
    for x in (dc - 5, dc + 4):
        g.box(x, 2, z0 - 1, x + 1, 16, z0, "bark")
    g.box(dc - 5, 16, z0 - 1, dc + 5, 17, z0, "bark")
    # side windows (both X walls) and one front window each side of the door
    for wx in (x0, x1 - 1):
        for wz in (z0 + 6, z1 - 12):
            g.box(wx, 8, wz, wx + 1, 13, wz + 6, "window")
            g.box(wx, 8, wz + 2, wx + 1, 13, wz + 4, "window.light")  # glazing bar
            ox = wx - 1 if wx == x0 else wx + 1
            g.box(ox, 7, wz - 1, ox + 1, 8, wz + 7, "bark")  # sill
            g.box(ox, 13, wz - 1, ox + 1, 14, wz + 7, "bark")  # head
            g.box(ox, 8, wz - 2, ox + 1, 13, wz - 1, "cloth")  # shutters
            g.box(ox, 8, wz + 6, ox + 1, 13, wz + 7, "cloth")
    for fx in (x0 + 3, x1 - 8):
        g.box(fx, 8, z0, fx + 5, 12, z0 + 1, "window")
        g.box(fx - 1, 7, z0 - 1, fx + 6, 8, z0, "bark")
        g.box(fx - 1, 12, z0 - 1, fx + 6, 13, z0, "bark")
    # gable roof: ridge along X, steps up 1 per 1 inward, overhang 2 past the walls on every side
    rz0, rz1 = z0 - 3, z1 + 3
    depth = rz1 - rz0
    for i in range(depth // 2 + 1):
        y = wall_top + i
        za, zb = rz0 + i, rz1 - i
        if za >= zb:
            break
        # roof is a 2-voxel slab on each slope; the gable wall fills between, set back under the overhang
        if za + 2 >= zb - 2:
            g.box(x0 - 2, y, za, x1 + 2, y + 1, zb, "roof")
        else:
            g.box(x0 - 2, y, za, x1 + 2, y + 1, za + 2, "roof")
            g.box(x0 - 2, y, zb - 2, x1 + 2, y + 1, zb, "roof")
        ga, gb = max(z0, za + 2), min(z1, zb - 2)
        if ga < gb:
            g.box(x0, y, ga, x1, y + 1, gb, "wood")
    roof = g.is_("roof")
    # shingle rows: alternate tone every other step, darker eaves, light ridge cap
    g.paint(roof & ((g.Y - wall_top) % 2 == 1), "roof.light")
    g.paint(roof & (g.Y == wall_top), "roof.shade")
    ridge_y = int(np.max(np.where(roof)[1]))
    g.box(x0 - 3, ridge_y + 1, D // 2 - 1, x1 + 3, ridge_y + 2, D // 2 + 1, "trim")
    g.speckle(roof, "roof.shade", 0.08, seed=4)
    gab = g.is_("wood") & (g.Y >= wall_top)
    g.planks(gab, ("wood", "wood.shade"), width=1, axis="y", seed=6)
    # chimney through the back slope
    chx, chz = x1 - 7, z1 - 5
    g.box(chx, wall_top, chz, chx + 4, ridge_y + 4, chz + 4, "stone")
    g.box(chx - 1, ridge_y + 3, chz - 1, chx + 5, ridge_y + 4, chz + 5, "stone")
    g.box(chx + 1, ridge_y + 3, chz + 1, chx + 3, ridge_y + 4, chz + 3, None)
    ch = (g.X >= chx - 1) & (g.X < chx + 5) & (g.Z >= chz - 1) & (g.Z < chz + 5) & (g.Y >= wall_top) & g.is_("stone")
    g.bricks(ch, ("stone", "stone.shade", "stone.light"), length=2, height=1, seed=2)
    # lantern left of the door: bracket, glow cube, cap
    lx = dc - 7
    g.box(lx, 12, z0 - 2, lx + 1, 13, z0, "metal")
    g.box(lx, 10, z0 - 3, lx + 1, 12, z0 - 2, "glow")
    g.box(lx, 12, z0 - 3, lx + 1, 13, z0 - 2, "metal")
