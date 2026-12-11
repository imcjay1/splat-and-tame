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
    "size": lambda p, tile: {"A": (28, 44, 36), "B": (44, 48, 36), "C": (44, 64, 64)}[p["variant"]],
    "budget": 5000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def hprof(x, w=28):
    dx = abs(x + 0.5 - w / 2.0)
    return 14 + (14 - dx) * (8 / 4.5) if dx >= 9.5 else 22 + (9.5 - dx) * (6 / 9.5)


def build(g, ctx):
    W, Hh, D = g.shape
    if ctx.params["variant"] == "C":
        return big(g, W, Hh, D)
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


def big(g, W, Hh, D):
    """O_Barn_C: the big hayloft barn, 22 x 32 studs body (24+ studs long), gambrel roof, a front porch zone (z 0..6) for
    the hayloft hoist beam. Big X-braced double doors, an open hayloft door with spilling hay, two cupolas, a lean-to
    shed on +X with a water trough, hay bales, a wagon wheel. Front faces -Z."""
    BW, ZO = 40, 6
    def prof(x):
        dx = abs(x + 0.5 - BW / 2.0)
        return 22 + (20 - dx) * (10 / 6.0) if dx >= 14 else 32 + (14 - dx) * (8 / 14.0)
    hp = np.floor(np.array([prof(x) for x in range(BW)])).astype(int)
    g.chamfer_box(0, 0, ZO, BW, 3, D, "stone", corner=1)
    for x in range(BW):
        g.box(x, 3, ZO + 1, x + 1, int(hp[x]) - 2, D - 1, "roof")
        g.box(x, 3, ZO, x + 1, int(hp[x]) - 2, ZO + 1, "roof")
        g.box(x, int(hp[x]) - 2, ZO, x + 1, int(hp[x]), D, "rock")
    wl = g.is_("roof")
    boards_y(g, wl, width=2, roles=("roof", "roof", "roof.shade", "roof.light"), seed=7, grain=0.05)
    rs = g.is_("rock")
    g.paint(rs & (g.Z % 6 < 1), "rock.shade")
    g.paint(rs & (H(g, g.X, g.Y, g.Z, 3) > 0.85), "stone.shade")
    g.paint(rs & ((g.Z < ZO + 1) | (g.Z >= D - 1)), "trim")
    g.paint(wl & (g.Y == 3), "trim")
    f = ZO
    # big doors
    g.box(10, 3, f, 30, 25, f + 2, None)
    g.box(10, 3, f + 2, 30, 25, f + 3, "wood")
    for x in (9, 30):
        g.box(x, 3, f, x + 1, 26, f + 1, "trim")
    g.box(9, 25, f, 31, 26, f + 1, "trim")
    g.box(19, 3, f + 1, 21, 25, f + 2, "trim")
    for (xa, xb) in ((10, 19), (21, 30)):
        boards_y(g, region(g, xa, 3, f + 2, xb, 25, f + 3) & g.is_("wood"), width=1, seed=xa, grain=0.0)
        n = xb - xa
        for i in range(22):
            xx = xa + (i * n) // 22
            g.set(xx, 3 + i, f + 1, "trim")
            g.set(xb - 1 - (i * n) // 22, 3 + i, f + 1, "trim")
    # hayloft door, open, hay spilling
    g.box(15, 32, f, 25, 44, f + 1, None)
    g.box(15, 32, f + 1, 25, 44, f + 2, "path")
    g.paint(region(g, 15, 32, f + 1, 25, 44, f + 2) & (H(g, g.X, g.Y, g.Z, 5) > 0.5), "path.light")
    for (xa, xb, y0, y1) in ((14, 15, 31, 45), (25, 26, 31, 45), (14, 26, 44, 45)):
        g.box(xa, y0, f, xb, y1, f + 1, "trim")
    g.box(15, 29, f - 3 if False else 0, 25, 32, f + 1, "path") if False else None
    g.box(16, 30, f, 24, 32, f + 3, "path")                                     # hay hanging out of the door
    g.paint(region(g, 16, 30, f, 24, 32, f + 3), "path.light")
    # hoist beam over the loft door and hook, in the porch zone
    g.box(19, 48, 0, 21, 50, f + 6, "bark")
    g.box(19, 44, 0, 21, 48, 1, "bark")
    g.box(19, 40, 0, 21, 44, 1, "metal")
    g.box(18, 38, 0, 22, 40, 2, "metal")
    # twin cupolas and weathervane
    cz = ZO + (D - ZO) // 2
    for cxx in (12, 28):
        g.box(cxx - 3, 40, cz - 3, cxx + 3, 47, cz + 3, "trim") if False else None
    for cxx in (20,):
        g.box(cxx - 4, 41, cz - 4, cxx + 4, 49, cz + 4, "trim")
        g.box(cxx - 3, 43, cz - 4, cxx + 3, 47, cz - 3, "window")
        g.box(cxx - 3, 43, cz + 3, cxx + 3, 47, cz + 4, "window")
        g.box(cxx - 5, 49, cz - 5, cxx + 5, 51, cz + 5, "rock")
        g.box(cxx - 3, 51, cz - 3, cxx + 3, 54, cz + 3, "rock")
        g.box(cxx - 1, 54, cz - 1, cxx + 1, 60, cz + 1, "bark")
        g.box(cxx - 4, 57, cz, cxx + 4, 58, cz + 1, "gold")
        g.box(cxx + 3, 58, cz, cxx + 6, 61, cz + 1, "gold")
    # lantern, small side windows, hay bales and a wagon wheel at the front
    lantern(g, 6, 20, f, size=2)
    lantern(g, 33, 20, f, size=2)
    for z in range(ZO + 10, D - 6, 12):
        g.box(0, 9, z, 1, 16, z + 4, "window")
    for (bx, by, bz, bw, bh) in ((1, 3, 1, 8, 5), (31, 3, 1, 8, 5), (3, 8, 2, 5, 4)):
        g.chamfer_box(bx, by, bz, bx + bw, by + bh, bz + 5, "path", corner=1)
    hb = g.is_("path") | g.is_("path.light")
    g.paint(hb & (g.Z < ZO) & (g.X % 3 == 0) & (g.Y < 14), "path.shade")
    g.paint(hb & (g.Z < ZO) & (g.Y % 3 == 1), "cloth.shade")
    cx2, cy2 = 36, 8
    dxw, dyw = g.X + 0.5 - cx2, g.Y + 0.5 - cy2
    rr = np.sqrt(dxw ** 2 + dyw ** 2)
    g.fill((rr > 3.0) & (rr < 5.0) & (g.Z == 1) & (g.Y >= 3) & (g.X > 30), "wood")
    g.fill((rr < 1.5) & (g.Z == 1) & (g.X > 30), "bark")
    # lean-to shed on +X (outside the main body, x 40..44) with a trough
    g.box(40, 3, ZO + 6, 44, 18, ZO + 30, "roof")
    for i in range(4):
        g.box(40 + i, 18 + i * 0, ZO + 6, 41 + i, 19, ZO + 30, "rock") if False else None
    g.box(40, 16, ZO + 6, 44, 18, ZO + 30, "rock")
    g.paint(g.is_("roof") & (g.X >= 40) & (g.Z > ZO + 6), "roof")
    g.box(41, 3, ZO + 33, 44, 6, ZO + 47, "wood")
    g.box(42, 5, ZO + 34, 44, 6, ZO + 46, "water")
    moss(g, g.is_any("stone") & (g.Y < 3), role="grass", chance=0.3, seed=9)
    ashlar(g, g.is_("stone") & (g.Y < 3), course=2, lens=(5, 4), seed=3, joint_chance=0.5)
