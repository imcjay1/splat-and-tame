"""Toffee waterfall, the Toffee Falls set-piece: a three-tier rock-candy cliff with a thick toffee sheet pouring down
its front (-Z), a lip at the top, bead drips at every ledge and a puddle with froth at the foot. 20 studs wide, 32
tall. Variants A toffee, B chocolate fall. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(fall=TOFFEE, streak=CARAMEL, cliff=PINK, pool=CARAMEL), "B": dict(fall=CHOC, streak=MILK, cliff=MINT, pool=MILK)}

META = {
    "name": "C_ToffeeFall",
    "category": "building",
    "tags": ["candy", "setpiece", "waterfall", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (44, 66, 34),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    fall, streak, cliff, pool = L["fall"], L["streak"], L["cliff"], L["pool"]
    cx = W // 2
    # cliff tiers (back to the +Z side), each stepping in and back
    tiers = [(0, 4, 20, 8, 34), (3, 20, 40, 12, 34), (7, 40, 60, 16, 34)]
    for (inset, y0, y1, zf, zb) in tiers:
        g.chamfer_box(inset, y0, zf, W - inset, y1, zb, cliff, corner=3, top=1)
    g.chamfer_box(0, 0, 8, W, 4, 34, cliff, corner=3)
    g.strata([(7, sh(cliff)), (11, cliff), (13, CREAM), (22, lt(cliff)), (26, cliff), (28, CREAM), (44, lt(cliff)), (50, cliff),
              (52, CREAM), (99, lt(cliff))], wobble=2, under=(cliff, sh(cliff), lt(cliff)), scale=5)
    g.paint(g.exposed_top() & g.is_any(cliff, lt(cliff), sh(cliff)), lt(cliff))
    # crumbly top edge: sugar lumps and a few gumdrops instead of a tidy cap
    rng = ctx.rng
    for _ in range(9):
        x, z = int(rng.integers(8, W - 10)), int(rng.integers(20, 32))
        g.chamfer_box(x, 60, z, x + 4, 63, z + 4, CREAM, corner=1)
    for (x, z, r, role) in ((8, 26, 4, MINT), (14, 29, 3, LEMON), (31, 27, 4, LILAC), (36, 25, 3, PINK)):
        dome(g, x, 60, z, r, int(r * 1.1), role)
    # the fall: one flowing sheet 3 voxels proud of the cliff, its edges wobbling and widening toward the foot
    nz = noise.value2d(1, H, 4.0, g.seed + 9)[0] if False else None
    wob = noise.value2d(H, 1, 5.0, g.seed + 9)[:, 0]
    faces = [(60, 41, 12), (41, 21, 12 - 4 + 1), (21, 5, 8)]       # (ytop, ybot, face z) per tier
    fm = np.zeros(g.shape, bool)
    for (ytop, ybot, zf) in faces:
        for y in range(ybot, ytop):
            half = 6 + (60 - y) * 0.13 + wob[y] * 2.4
            xa, xb = int(cx - half), int(cx + half)
            g.box(xa, y, zf - 3, xb, y + 1, zf, fall)
            fm[xa:xb, y, zf - 3:zf] = True
        # lip: a rounded bulge where the sheet leaves each ledge
        half = 6 + (60 - ytop) * 0.13 + 2
        g.box(int(cx - half) - 1, ytop - 2, zf - 4, int(cx + half) + 1, ytop, zf - 2, fall)
        fm[int(cx - half) - 1:int(cx + half) + 1, ytop - 2:ytop, zf - 4:zf - 2] = True
    g.box(cx - 8, 58, 12, cx + 8, 60, 16, fall)
    n3 = noise.value3d(g.shape, 3.5, g.seed + 21, octaves=2)
    g.paint(fm & (n3 > 0.62), streak)
    g.paint(fm & (n3 < 0.2), sh(fall))
    g.paint(g.exposed_top() & fm, streak)
    # bead drips hanging from the foot of each fall
    for (ytop, ybot, zf) in faces:
        for x in range(cx - 7, cx + 8, 5):
            g.box(x, ybot - 3, zf - 3, x + 2, ybot, zf - 1, fall)
            g.box(x, ybot - 4, zf - 3, x + 2, ybot - 3, zf - 2, streak)
    # puddle and froth
    g.chamfer_box(5, 0, 0, W - 5, 3, 9, pool, corner=3)
    g.paint(g.exposed_top() & g.is_(pool), lt(pool))
    for (x, z, r) in ((12, 3, 2.5), (20, 2, 3), (28, 4, 2.5), (33, 2, 2)):
        ball(g, x, 4, z, r, CREAM)
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
