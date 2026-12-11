"""Giant ice-cream cone, a Sugar Shelf hero: a waffle cone on a small foot, two scoops with a drip skirt running down over the
cone rim, sprinkles, a wafer stick and a cherry. 14 studs wide, about 36 tall. Variants A strawberry and mint, B chocolate and
vanilla, C lemon and lilac. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": [PINK, LILAC], "B": [MILK, CREAM], "C": [LEMON, PINK]}

META = {
    "name": "C_IceCreamCone",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (28, 76, 28),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    s1, s2 = LOOK[ctx.params["variant"]]
    cx = cz = W // 2
    rng = ctx.rng
    disc(g, cx, cz, 5, 0, 2, CREAM)
    cone = g.stepped_frustum(cx, cz, 3.0, 11.5, 2, 36, WAFER)
    ang = np.arctan2(g.Z + 0.5 - cz, g.X + 0.5 - cx)
    cell = (np.floor((ang / np.pi + 1) * 8).astype(int) + g.Y // 3) % 2
    g.paint(cone & (cell == 1), sh(WAFER))
    g.paint(cone & (g.Y >= 34), lt(WAFER))
    # scoops
    ball(g, cx, 42, cz, 12.5, s1, sy=0.9)
    ring(g, cx, cz, 13.2, 0, 34, 38, s1)
    ball(g, cx, 55, cz, 10.5, s2, sy=0.92)
    ring(g, cx, cz, 11.2, 0, 51, 54, s2)
    # drip skirt over the cone rim
    for k in range(11):
        a = 2 * np.pi * k / 11 + 0.2
        px, pz = int(cx + 12.4 * np.cos(a)), int(cz + 12.4 * np.sin(a))
        ln = int(rng.integers(4, 11))
        g.box(px - 1, 36 - ln, pz - 1, px + 1, 36, pz + 1, s1)
        g.box(px - 1, 35 - ln, pz - 1, px + 1, 36 - ln, pz + 1, sh(s1))
    for k in range(7):
        a = 2 * np.pi * k / 7 + 1.0
        px, pz = int(cx + 10.4 * np.cos(a)), int(cz + 10.4 * np.sin(a))
        g.box(px - 1, 51 - int(rng.integers(3, 8)), pz - 1, px + 1, 51, pz + 1, s2)
    g.paint(g.is_(s1) & g.exposed_top(), lt(s1))
    g.paint(g.is_(s2) & g.exposed_top(), lt(s2))
    sprinkles(g, g.is_(s1) | g.is_(lt(s1)) | g.is_(s2) | g.is_(lt(s2)), [PINK, MINT, LEMON, LILAC, CREAM], chance=0.05)
    # wafer stick and cherry
    g.box(cx + 4, 60, cz - 1, cx + 6, 74, cz + 1, WAFER)
    g.paint(g.is_(WAFER) & (g.Y > 60) & (g.Y % 4 < 2), sh(WAFER))
    ball(g, cx - 2, 68, cz, 3.0, "berry")
    g.box(cx - 2, 71, cz, cx - 1, 75, cz + 1, CHOC)
