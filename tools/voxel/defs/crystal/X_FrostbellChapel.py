"""Frostbell Chapel set-piece: a bell tower with an open belfry, a hanging gold bell with a glowing clapper, a lancet door
with a rose window, and a long nave with lit lancet windows, buttresses and a snow-dusted gable roof. Crystals grow
at the corners. About 22 x 34 x 30 studs. Front (door) is -Z. Variants A lilac roof, B ice-blue roof. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrostbellChapel", "category": "building", "tags": ["building", "landmark", "solid", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (44, 72, 60), "budget": 8000,
    "variants": {"A": {"roof": ("roof", "roof.light", "roof.shade"), "cry": ("leaf", "leaf_alt")},
                 "B": {"roof": ("leaf", "leaf.light", "leaf.shade"), "cry": ("leaf_alt", "leaf")}},
}


def build(g, ctx):
    W, H, D = g.shape
    r0, r1, r2 = ctx.params["roof"]
    cry = ctx.params["cry"]
    cx = 22
    # plinth and front steps
    g.chamfer_box(0, 0, 0, 44, 2, 60, "stone", corner=2)
    g.box(14, 0, 0, 30, 1, 3, "stone")
    g.bricks(g.is_("stone"), ("stone", "stone", "stone.light"), length=3, height=1)
    # nave walls and buttresses
    g.box(7, 2, 22, 37, 22, 58, "stone")
    g.box(7, 2, 22, 9, 22, 58, "stone"); g.box(35, 2, 22, 37, 22, 58, "stone")
    for zc in (35, 45):
        for x0 in (5, 37):
            g.box(x0, 2, zc - 1, x0 + 2, 13, zc + 1, "stone")
            g.box(x0, 13, zc - 1, x0 + 2, 14, zc + 1, "stone.light")
    nave = g.is_("stone") & (g.Z >= 22) & (g.Y >= 2) & (g.X >= 7) & (g.X < 37)
    g.bricks(nave, ("stone", "stone", "stone.light", "stone.light"), length=4, height=2, seed=2)
    g.paint(nave & (g.Y == 2), "leaf.light")
    g.paint(nave & (g.Y == 21), "leaf.light")
    # lancet windows on both sides
    for wx in (7, 36):
        for zc in (29, 40, 51):
            g.box(wx, 8, zc - 2, wx + 1, 15, zc + 2, "window")
            g.box(wx, 15, zc - 1, wx + 1, 17, zc + 1, "window")
            g.box(wx, 9, zc - 1, wx + 1, 16, zc + 1, "glow")
            ox = wx - 1 if wx == 7 else wx + 1
            g.box(ox, 7, zc - 3, ox + 1, 8, zc + 3, "leaf.light")
            g.box(ox, 8, zc - 3, ox + 1, 15, zc - 2, "leaf.light"); g.box(ox, 8, zc + 2, ox + 1, 15, zc + 3, "leaf.light")
            g.box(ox, 15, zc - 2, ox + 1, 16, zc + 2, "leaf.light")
    # nave roof: solid gable wedge, ridge along Z, 2 voxels of overhang each side
    for i in range(18):
        y = 22 + i
        xa, xb = 5 + i, 39 - i
        if xa >= xb:
            break
        g.box(xa, y, 22, xb, y + 1, 59, r0)
    roof = g.is_(r0) & (g.Z >= 22)
    g.paint(roof & ((g.Y - 22) % 2 == 1), r1)
    g.paint(roof & (g.Y == 22), r2)
    ridge = int(np.max(np.where(roof)[1]))
    g.box(19, ridge + 1, 22, 25, ridge + 2, 59, "trim")
    # gable end (back) wall with a round window
    g.box(8, 22, 57, 36, 22 + 14, 59, "stone")
    for i in range(14):
        g.box(8, 22 + i, 57, 9 + i, 23 + i, 59, None)
        g.box(36 - i, 22 + i, 57, 36, 23 + i, 59, None)
    # tower: walls, belt courses, door, rose window
    g.box(12, 2, 4, 32, 30, 24, "stone")
    tw = (g.X >= 12) & (g.X < 32) & (g.Z >= 4) & (g.Z < 24) & (g.Y >= 2) & (g.Y < 30) & g.is_("stone")
    g.bricks(tw, ("stone", "stone", "stone.light", "stone.light"), length=4, height=2, seed=5)
    for y in (16, 29):
        g.box(11, y, 3, 33, y + 1, 25, "leaf.light")
    for (a, b) in ((11, 14), (30, 33)):
        for (c, d) in ((3, 6), (22, 25)):
            g.box(a, 2, c, b, 29, d, "leaf.light")
    g.box(cx - 4, 2, 4, cx + 4, 15, 6, None)
    g.box(cx - 3, 15, 4, cx + 3, 17, 6, None)
    door = (g.X >= cx - 4) & (g.X < cx + 4) & (g.Y >= 2) & (g.Y < 17) & (g.Z == 6)
    g.fill(door & ~((g.Y >= 15) & ((g.X < cx - 3) | (g.X >= cx + 3))), "roof.shade")
    g.planks(g.is_("roof.shade") & (g.Z == 6), ("roof.shade", "bark", "roof.shade"), width=2, axis="x", seed=3)
    g.set(cx + 2, 8, 5, "gold")
    for x in (cx - 5, cx + 4):
        g.box(x, 2, 3, x + 1, 16, 4, "trim")
    g.box(cx - 5, 16, 3, cx + 5, 17, 4, "trim")
    g.box(cx - 1, 21, 3, cx + 1, 26, 4, "glow"); g.box(cx - 3, 23, 3, cx + 3, 24, 4, "glow")
    g.box(cx - 2, 20, 3, cx + 2, 21, 4, "trim"); g.box(cx - 2, 26, 3, cx + 2, 27, 4, "trim")
    # belfry: four posts, open arches both ways, a hanging bell
    g.box(12, 30, 4, 32, 44, 24, "stone")
    g.box(17, 32, 3, 27, 40, 25, None); g.box(19, 40, 3, 25, 42, 25, None)
    g.box(11, 32, 9, 33, 40, 19, None); g.box(11, 40, 11, 33, 42, 17, None)
    bf = (g.Y >= 30) & g.is_("stone") & (g.X >= 12) & (g.X < 32) & (g.Z >= 4) & (g.Z < 24)
    g.bricks(bf, ("stone", "stone", "stone.light"), length=3, height=2, seed=7)
    g.box(11, 43, 3, 33, 44, 25, "leaf.light")
    g.box(12, 41, 13, 32, 42, 15, "bark")
    for i, wd in enumerate((6, 6, 5, 5, 4, 3)):
        yy = 34 + i
        lay(g, cx - wd // 2 - 0, yy, 14 - wd // 2, cx - wd // 2 + wd, 14 - wd // 2 + wd, "gold.light" if i > 3 else "gold", 1 if wd > 4 else 0)
    g.box(cx - 1, 40, 13, cx + 1, 41, 15, "metal")
    g.box(cx - 1, 32, 13, cx + 1, 34, 15, "glow")
    # tower roof: stepped pyramid with shingle rows, then a crystal finial
    for i in range(12):
        hf = 12 - i
        if hf < 2:
            break
        g.chamfer_box(cx - hf, 44 + i, 14 - hf, cx + hf, 45 + i, 14 + hf, r0, corner=1 if hf > 3 else 0)
    tr = g.is_(r0) & (g.Y >= 44)
    g.paint(tr & ((g.Y - 44) % 2 == 1), r1)
    g.paint(tr & (g.Y == 44), r2)
    shard(g, cx, 14, 55, 3, 15, role=cry[0], q=1, tip="glow", lit=False)
    # crystals at the plinth corners and rear
    for (x, z, c, h, ro) in ((3, 4, (-1, -1), 12, cry[0]), (41, 4, (1, -1), 10, cry[1]), (3, 56, (-1, 1), 14, cry[1]),
                             (41, 56, (1, 1), 12, cry[0]), (3, 30, (-2, 0), 8, cry[0]), (41, 31, (2, 0), 9, cry[1])):
        shard(g, x, z, 2, 4, h, lean=(c[0] * 2, c[1] * 2), role=ro, q=1)
    tops = g.exposed_top()
    g.speckle(tops & g.is_any(r0, r1, r2), "grass", 0.5, seed=1)
    g.speckle(tops & g.is_any(r0, r1, r2), "grass.light", 0.2, seed=2)
    g.paint(tops & g.is_any("stone", "stone.light", "stone.shade", "leaf.light") & (g.Y > 20), "grass")
    g.paint(tops & g.is_any("stone", "stone.shade") & (g.Y <= 3), "grass")
