"""Toffee waterfall, the Toffee Falls set-piece: one smooth leaning cliff of rock candy with a single toffee sheet
pouring down its front (-Z), meandering gently and widening toward the foot, a rolled lip at the top, bead drips and a
puddle with froth at the foot. 22 studs wide, 33 tall. Variants A toffee, B chocolate fall. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(fall=TOFFEE, streak=CARAMEL, cliff=PINK, pool=CARAMEL), "B": dict(fall=CHOC, streak=MILK, cliff=MINT, pool=MILK)}

META = {
    "name": "C_ToffeeFall",
    "category": "building",
    "tags": ["candy", "setpiece", "waterfall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (44, 66, 34),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}

TOP = 60


def zfront(y):
    """Front face z of the cliff at height y: it leans back as it rises."""
    return int(8 + 9 * (y / TOP) ** 1.5)


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    fall, streak, cliff, pool = L["fall"], L["streak"], L["cliff"], L["pool"]
    cx = W // 2
    rng = ctx.rng
    # one leaning cliff, narrowing as it rises, with a gently wavering outline
    g.chamfer_box(2, 0, 6, W - 2, 3, 34, cliff, corner=3)
    for y in range(2, TOP, 2):
        t = y / TOP
        half = int(20 - 7 * t + 1.0 * np.sin(y / 9.0))
        g.box(cx - half, y, zfront(y), cx + half, y + 2, 34, cliff)
    g.strata([(9, sh(cliff)), (13, cliff), (24, lt(cliff)), (30, cliff), (46, lt(cliff)), (52, cliff), (99, lt(cliff))],
             wobble=2, under=(cliff, sh(cliff), lt(cliff)), scale=5)
    g.paint(g.exposed_top() & g.is_any(cliff, lt(cliff), sh(cliff)), lt(cliff))
    # crumbly top: sugar lumps and a few gumdrops
    for _ in range(7):
        x, z = int(rng.integers(10, W - 12)), int(rng.integers(22, 31))
        g.chamfer_box(x, TOP, z, x + 4, TOP + 3, z + 4, CREAM, corner=1)
    for (x, z, r, role) in ((9, 27, 4, MINT), (14, 30, 3, LEMON), (31, 28, 4, LILAC), (35, 26, 3, PINK)):
        dome(g, x, TOP, z, r, int(r * 1.1), role)
    # the fall: one continuous sheet that follows the slope, meandering and flaring toward the foot
    wob = noise.value2d(H, 1, 5.0, g.seed + 9)[:, 0]
    fm = np.zeros(g.shape, bool)
    for y in range(4, TOP + 2, 2):
        t = y / TOP
        c = cx + int(round(2.5 * np.sin(y / 9.0)))
        half = 5.5 + (1 - t) * 5.0 + wob[y] * 1.8
        xa, xb = int(c - half), int(c + half)
        zf = zfront(y)
        g.box(xa, y, zf - 3, xb, y + 2, zf, fall)
        fm[xa:xb, y:y + 2, zf - 3:zf] = True
    # rolled lip where it leaves the top
    c = cx + int(round(2.5 * np.sin(TOP / 9.0)))
    g.box(c - 7, TOP - 3, zfront(TOP) - 4, c + 7, TOP, zfront(TOP) - 1, fall)
    g.box(c - 6, TOP, zfront(TOP) - 3, c + 6, TOP + 2, zfront(TOP) + 8, fall)
    fm[c - 7:c + 7, TOP - 3:TOP, zfront(TOP) - 4:zfront(TOP) - 1] = True
    fm[c - 6:c + 6, TOP:TOP + 2, zfront(TOP) - 3:zfront(TOP) + 8] = True
    n3 = noise.value3d(g.shape, 3.5, g.seed + 21, octaves=2)
    g.paint(fm & (n3 > 0.62), streak)
    g.paint(fm & (n3 < 0.2), sh(fall))
    # bead drips at the foot of the sheet, and a flare into the puddle
    c0 = cx + int(round(2.5 * np.sin(4 / 9.0)))
    for x in range(c0 - 9, c0 + 10, 6):
        g.box(x, 2, 5, x + 2, 5, 8, fall)
    g.chamfer_box(5, 0, 0, W - 5, 3, 10, pool, corner=3)
    g.paint(g.exposed_top() & g.is_(pool), lt(pool))
    for (x, z, r) in ((12, 3, 2.5), (20, 2, 3), (28, 4, 2.5), (33, 2, 2)):
        ball(g, x, 4, z, r, CREAM)
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
