"""Giant cupcake tower, a Sugar Shelf hero: three cupcakes stacked on frosting plateaus, pleated wrappers, piped swirl and a
cherry on top. 18 studs wide, about 31 tall. Variants A pink icing, B mint, C chocolate. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(ice=PINK, case=[LEMON, CREAM]), "B": dict(ice=MINT, case=[PINK, CREAM]), "C": dict(ice=MILK, case=[CREAM, LILAC])}

META = {
    "name": "C_CupcakeTower",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (36, 68, 36),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}

TIERS = [(11, 14, 15), (8, 10.5, 12), (5.5, 7.5, 10)]


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    ice, cx, cz = L["ice"], W // 2, D // 2
    rng = ctx.rng
    y = 0
    for i, (r0, r1, h) in enumerate(TIERS):
        case = pleated_cup(g, cx, cz, y, y + h, r0, r1, L["case"], pleats=10 - 2 * i)
        g.paint(case & (g.Y == y + h - 1), CREAM)
        if i == 0:
            g.paint(case & (g.Y == 0), sh(L["case"][0]))
        ring(g, cx, cz, r1 + 1.6, 0, y + h - 2, y + h + 1, ice)
        for k in range(10 - 2 * i):
            a = rng.random() * 2 * np.pi
            px, pz = int(cx + (r1 + 1.0) * np.cos(a)), int(cz + (r1 + 1.0) * np.sin(a))
            g.box(px, y + h - 2 - int(rng.integers(1, 4)), pz, px + 2, y + h - 1, pz + 2, ice)
        y += h
        if i < len(TIERS) - 1:
            nr0 = TIERS[i + 1][0]
            disc(g, cx, cz, r1 + 0.6, y - 1, y + 2, ice)
            disc(g, cx, cz, nr0 + 2.5, y + 2, y + 4, ice)
            y += 4
        else:
            top = icing_dollop(g, cx, cz, y, r1 + 0.6, ice, layers=5)
            ball(g, cx, top + 2, cz, 2.4, "berry")
            g.box(cx, top + 4, cz, cx + 1, top + 6, cz + 1, CHOC)
    g.paint(g.exposed_top() & g.is_(ice), lt(ice))
    sprinkles(g, g.is_(ice) | g.is_(lt(ice)), [MINT, LEMON, LILAC, CREAM, PINK], chance=0.06)
