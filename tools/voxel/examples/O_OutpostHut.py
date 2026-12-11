"""O_OutpostHut: outpost hut, 12 x 12 x 14 studs (S tier). Stone plinth, plank walls with dark corner posts, a
3 x 6 stud door recessed into the front (-Z), shuttered windows, a stepped gable roof with overhang and ridge cap, a
chimney and a lantern by the door (Neon part)."""

META = {
    "tier": "S",
    "tags": ["building", "solid"],
    "palettes": ["meadow_a", "candy_a", "crystal_a", "storm_a"],
    "size": (24, 28, 24),
    "variants": {"A": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    x0, x1, z0, z1 = 3, 21, 4, 20
    g.box(x0 - 1, 0, z0 - 1, x1 + 1, 2, z1 + 1, "stone")
    g.box(W // 2 - 4, 0, z0 - 3, W // 2 + 4, 1, z0 - 1, "stone.shade")  # front step
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), length=3, height=1)
    wall_top = 15
    g.box(x0, 2, z0, x1, wall_top, z1, "wood")
    g.planks(g.is_("wood"), ("wood", "wood.light"), width=2, axis="x")
    for cx in (x0, x1 - 2):
        for cz in (z0, z1 - 2):
            g.box(cx, 2, cz, cx + 2, wall_top, cz + 2, "bark")
    g.box(x0, wall_top - 1, z0, x1, wall_top, z1, "bark")
    # door: 6 x 12 opening, door leaf recessed 1
    dc = W // 2
    g.box(dc - 3, 2, z0, dc + 3, 14, z0 + 1, None)
    g.box(dc - 3, 2, z0 + 1, dc + 3, 14, z0 + 2, "wood.shade")
    g.set(dc + 1, 7, z0 + 1, None)
    g.set(dc + 1, 7, z0, "gold")
    g.box(dc - 4, 2, z0 - 1, dc - 3, 15, z0, "bark")
    g.box(dc + 3, 2, z0 - 1, dc + 4, 15, z0, "bark")
    g.box(dc - 4, 14, z0 - 1, dc + 4, 15, z0, "bark")
    # windows on both side walls with Cloth1 shutters
    for wx, ox in ((x0, x0 - 1), (x1 - 1, x1)):
        g.box(wx, 7, 10, wx + 1, 11, 14, "window")
        g.box(ox, 6, 9, ox + 1, 7, 15, "bark")
        g.box(ox, 7, 8, ox + 1, 11, 9, "cloth")
        g.box(ox, 7, 15, ox + 1, 11, 16, "cloth")
    # gable roof, ridge along X: a 2-voxel slab per slope, gable wall set back under the overhang
    rz0, rz1 = z0 - 3, z1 + 3
    ridge = wall_top
    for i in range(0, 14):
        y, za, zb = wall_top + i, rz0 + i, rz1 - i
        if za >= zb:
            break
        ridge = y
        if za + 2 >= zb - 2:
            g.box(x0 - 2, y, za, x1 + 2, y + 1, zb, "roof")
        else:
            g.box(x0 - 2, y, za, x1 + 2, y + 1, za + 2, "roof")
            g.box(x0 - 2, y, zb - 2, x1 + 2, y + 1, zb, "roof")
            g.box(x0, y, max(z0, za + 2), x1, y + 1, min(z1, zb - 2), "wood")
    roof = g.is_("roof")
    g.paint(roof & ((g.Y - wall_top) % 2 == 1), "roof.light")
    g.paint(roof & (g.Y == wall_top), "roof.shade")
    g.box(x0 - 2, ridge + 1, D // 2 - 1, x1 + 2, ridge + 2, D // 2 + 1, "trim")
    # chimney through the back slope
    g.box(x1 - 6, wall_top, z1 - 4, x1 - 3, ridge + 3, z1 - 1, "stone")
    g.box(x1 - 6, ridge + 2, z1 - 4, x1 - 3, ridge + 3, z1 - 1, "stone.shade")
    # lantern on a bracket left of the door
    lx = dc - 6
    g.box(lx, 11, z0 - 2, lx + 1, 12, z0, "metal")
    g.box(lx, 9, z0 - 2, lx + 1, 11, z0 - 1, "glow")
