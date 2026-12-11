"""O_Barn_A / O_Barn_B: gambrel-roofed barn, 14 wide x 18 long studs (A) with the big double doors and a hayloft door in the
front gable (-Z). B adds a stone-footed silo on +X (22 x 18 studs). Red board-and-batten walls, white X-braced doors, grey
roof, a cupola with a weathervane, hay bales at the door and a lantern. Anchor = bottom centre of the whole grid."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Barn",
    "category": "building",
    "tags": ["barn", "farm", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": lambda p, tile: (28, 44, 36) if p["variant"] == "A" else (44, 48, 36),
    "budget": 4500,
    "variants": {"A": {}, "B": {}},
}


def hprof(x, w=28):
    dx = abs(x + 0.5 - w / 2.0)
    return 14 + (14 - dx) * (8 / 4.5) if dx >= 9.5 else 22 + (9.5 - dx) * (6 / 9.5)


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    BW = 28
    hp = np.floor(np.array([hprof(x) for x in range(BW)])).astype(int)
    g.chamfer_box(0, 0, 0, BW, 3, D, "stone", corner=1)
    for x in range(BW):
        g.box(x, 3, 1, x + 1, int(hp[x]) - 2, D - 1, "roof")                              # walls (red)
        g.box(x, int(hp[x]) - 2, 0, x + 1, int(hp[x]), D, "rock")                        # roof shell
        g.box(x, 3, 0, x + 1, int(hp[x]) - 2, 1, "roof")                                  # gable skin, front
    # gable fill front and back (walls up to the roof underside)
    # hollow the barn: interior not needed (mesh culls internal anyway)
    wl = g.is_("roof")
    boards_y(g, wl, width=2, roles=("roof", "roof", "roof.shade", "roof.light"), seed=5, grain=0.05)
    # roof paint: ridge/shingle bands
    rs = g.is_("rock")
    g.paint(rs & (g.Z % 6 < 1), "rock.shade")
    g.paint(rs & (H(g, g.X, g.Y, g.Z, 3) > 0.85), "stone.shade")
    # white trim along the rake and the eaves
    g.paint(rs & ((g.Z < 1) | (g.Z >= D - 1)), "trim")
    g.paint(wl & ((g.X < 1) | (g.X >= BW - 1)) & (g.Y > 3) & ((g.Z < 2) | (g.Z >= D - 2) | (g.Y > 11)), "trim") if False else None
    g.paint(wl & (g.Y == 3), "trim")
    # front: carve the door recess, frame with white, X braces
    g.box(8, 3, 0, 20, 17, 2, None)
    g.box(8, 3, 2, 20, 17, 3, "wood")
    g.box(7, 3, 0, 8, 18, 1, "trim")
    g.box(20, 3, 0, 21, 18, 1, "trim")
    g.box(7, 17, 0, 21, 18, 1, "trim")
    g.box(13, 3, 1, 15, 17, 2, "trim")                                               # centre post between leaves
    for (xa, xb) in ((8, 13), (15, 20)):
        boards_y(g, region(g, xa, 3, 2, xb, 17, 3) & g.is_("wood"), width=1, seed=xa, grain=0.0)
        for i in range(14):
            xx = xa + (i * (xb - xa)) // 14
            g.set(xx, 3 + i, 1, "trim")
            g.set(xb - 1 - (i * (xb - xa)) // 14, 3 + i, 1, "trim")
    # hayloft door above
    g.box(11, 20, 0, 17, 27, 1, None)
    g.box(11, 20, 1, 17, 27, 2, "wood")
    g.box(10, 20, 0, 11, 28, 1, "trim")
    g.box(17, 20, 0, 18, 28, 1, "trim")
    g.box(10, 27, 0, 18, 28, 1, "trim")
    g.box(12, 21, 1, 16, 26, 2, "path")                                              # hay showing
    g.paint(region(g, 12, 21, 1, 16, 26, 2) & (H(g, g.X, g.Y, g.Z, 5) > 0.5), "path.light")
    # hoist beam and hook
    g.box(13, 28, -0 if False else 0, 15, 30, 4, "bark") if False else None
    # cupola with weathervane on the ridge
    cz = D // 2
    g.box(11, 28, cz - 3, 17, 34, cz + 3, "trim")
    g.box(12, 30, cz - 3, 16, 33, cz - 2, "window")
    g.box(12, 30, cz + 2, 16, 33, cz + 3, "window")
    g.box(10, 34, cz - 4, 18, 36, cz + 4, "rock")
    g.box(12, 36, cz - 2, 16, 38, cz + 2, "rock")
    g.box(13, 38, cz - 1, 15, 42, cz + 1, "bark")
    g.box(11, 40, cz, 17, 41, cz + 1, "gold")
    g.box(16, 41, cz, 18, 43, cz + 1, "gold")
    # side windows (small, white shutters) and the lantern at the door
    for z in (10, 20, 28):
        for xa in (0, BW - 1):
            g.box(xa, 8, z, xa + 1, 13, z + 3, "window")
        g.box(0, 7, z - 1, 1, 14, z, "trim") if False else None
    lantern(g, 5, 14, 0, size=2)
    # hay bales and a pitchfork at the foot
    for (bx, bz) in ((1, 0), (21, 0)):
        g.chamfer_box(bx, 3, bz - 0, bx + 6, 7, bz + 4, "path", corner=1) if False else None
    g.chamfer_box(1, 3, 1, 7, 7, 5, "path", corner=1)
    g.chamfer_box(21, 3, 1, 27, 7, 5, "path", corner=1)
    g.chamfer_box(2, 7, 1, 6, 10, 4, "path.light", corner=1)
    hb = g.is_("path") | g.is_("path.light")
    g.paint(hb & (g.X % 3 == 0) & (g.Y < 10) & (g.Z < 6), "path.shade")
    g.paint(hb & (g.Y % 3 == 1) & (g.Z < 6), "cloth.shade")
    if B:
        cx, cz2, r = 36, 18, 7
        for y in range(0, 38):
            g.cylinder(cx, cz2, r, y, y + 1, "stone" if y < 6 else "trim")
        for i in range(8):
            g.cylinder(cx, cz2, r - (i * 1.0) * 0.85, 38 + i, 39 + i, "rock")
        g.cylinder(cx, cz2, 1, 46, 48, "gold")
        s = g.is_("trim") & (g.X >= 28)
        g.paint(s & ((g.Y + 3) % 8 < 1), "metal")
        g.paint(s & (H(g, g.X, g.Y, g.Z, 4) > 0.9), "stone.light")
        ashlar(g, g.is_("stone") & (g.X >= 28), course=2, lens=(4, 5), seed=6, joint_chance=0.5)
        g.box(cx - 2, 6, cz2 - r - 1, cx + 2, 14, cz2 - r + 1, "bark")             # silo door
        g.set(cx, 12, cz2 - r - 1, "gold") if False else None
        g.box(cx - 1, 24, cz2 - r, cx + 1, 28, cz2 - r + 1, "window") if False else None
    moss(g, g.is_any("stone") & (g.Y < 3), role="grass", chance=0.3, seed=9)
