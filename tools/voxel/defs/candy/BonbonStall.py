"""Bonbon stall, the Bonbon Bazaar market stall: a wafer counter with a striped scalloped awning on four cane poles, a
blank sign board on the awning front (for a SurfaceGui), bowls and jars of sweets on the counter and a hanging gumball
bunting. Open front (-Z). 20 x 14 studs, 21 tall. Variants A pink awning, B mint, C lilac and lemon. Anchor = base
centre."""
from _helpers_candy import *

LOOK = {"A": [PINK, CREAM], "B": [MINT, CREAM], "C": [LILAC, LEMON]}

META = {
    "name": "C_BonbonStall",
    "category": "building",
    "tags": ["candy", "stall", "building", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (40, 44, 28),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    aw = LOOK[ctx.params["variant"]]
    cx = W // 2
    # base slab and counter (wafer, with a caramel front panel)
    g.chamfer_box(0, 0, 0, W, 2, D, CREAM, corner=1)
    g.paint(g.is_(CREAM) & (g.Y == 0), sh(CREAM))
    g.chamfer_box(3, 2, 6, W - 3, 13, 14, WAFER, corner=1)
    g.paint(g.exposed_top() & g.is_(WAFER), lt(WAFER))
    g.box(4, 3, 5, W - 4, 11, 6, CARAMEL)
    g.paint(g.is_(CARAMEL) & (((g.X % 4) == 0) | (g.Y % 4 == 3)), sh(CARAMEL))
    g.box(2, 12, 5, W - 2, 14, 15, CREAM)                                       # counter top
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
    # four poles: cane-striped, 4 voxels square (back ones taller)
    for px, pz, top in ((2, 2, 34), (W - 6, 2, 34), (2, D - 7, 38), (W - 6, D - 7, 38)):
        g.box(px, 2, pz, px + 4, top, pz + 4, CREAM)
        stripe(g, g.is_(CREAM) & (g.X >= px) & (g.X < px + 4) & (g.Z >= pz) & (g.Z < pz + 4) & (g.Y >= 2) & (g.Y < top),
               [CREAM, aw[0]], g.Y + g.X, band=3)
    # back wall board: wafer panel
    g.box(5, 2, D - 6, W - 5, 30, D - 4, WAFER)
    g.paint(g.is_(WAFER) & (g.Z >= D - 6) & ((g.X % 4 == 0) | (g.Y % 4 == 0)), sh(WAFER))
    # awning: a slanted slab, higher at the back, striped across X, with a scalloped front hem
    for z in range(0, D):
        y = 34 + int((z) * 0.18) if False else 34 + int(z * 0.16)
        g.box(0, y, z, W, y + 2, z + 1, aw[0])
    awn = g.is_any(aw[0])
    awn_mask = (g.Y >= 34) & (g.Z < D) & awn
    g.paint(awn_mask & (((g.X // 4) % 2) == 1), aw[1])
    # scalloped hem: hang half-round tabs under the front edge
    for i in range(0, W, 4):
        role = aw[1] if (i // 4) % 2 == 1 else aw[0]
        g.box(i, 31, 0, i + 4, 34, 2, role)
        g.box(i + 1, 30, 0, i + 3, 31, 2, role)
    g.paint(g.exposed_top() & (g.Y >= 34) & g.solid, lt(aw[0]) if False else lt(aw[0])) if False else None
    top = g.exposed_top() & (g.Y >= 34)
    g.paint(top & g.is_(aw[0]), lt(aw[0]))
    g.paint(top & g.is_(aw[1]), lt(aw[1]) if aw[1] != CREAM else CREAM)
    # sign board above the awning front
    g.box(8, 38, 4, W - 8, 44, 6, CREAM)
    g.box(7, 37, 4, W - 7, 38, 6, WAFER)
    g.box(7, 44, 4, W - 7, 45, 6, WAFER) if H > 44 else None
    # goodies on the counter: bowl of gumdrops, jar-like stacks, a cupcake
    for x, role in ((8, PINK), (14, MINT), (20, LEMON)):
        g.cylinder(x, 10, 3, 14, 15, "gold")
        dome(g, x, 15, 10, 3, 3, role)
    for x, role in ((26, LILAC), (32, PINK)):
        g.chamfer_box(x - 2, 14, 8, x + 2, 20, 12, role, corner=1)
        g.chamfer_box(x - 1, 20, 9, x + 1, 22, 11, "gold", corner=0)
    g.paint(g.exposed_top() & g.is_any(PINK, MINT, LEMON, LILAC), "x") if False else None
    # bunting: a string of gumballs along the front under the awning
    for i, x in enumerate(range(4, W - 3, 6)):
        ball(g, x + 1, 27 - (1 if i % 2 else 0), 1.5, 1.7, SWEETS[i % len(SWEETS)])
