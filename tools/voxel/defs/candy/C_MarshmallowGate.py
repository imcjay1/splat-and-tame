"""Marshmallow castle gate, a Sugar Shelf hero: two fat marshmallow-cylinder pillars dipped in chocolate at the foot, a
lintel with a rounded passage between them (12 studs wide, 14 high), striped candy cones on the pillars and a flag. The
passage runs along Z. 28 studs wide, about 32 tall. Variants A pink caps, B mint, C chocolate. Anchor = base centre."""
from _helpers_candy import *

CAP = {"A": [PINK, CREAM], "B": [MINT, CREAM], "C": [MILK, CREAM]}

META = {
    "name": "C_MarshmallowGate",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid", "gate"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (56, 68, 20),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    cap = CAP[ctx.params["variant"]]
    cones = []
    for px in (cx - 20, cx + 20):
        disc(g, px, cz, 8.4, 0, 48, CREAM)
        m = ((g.X + 0.5 - px) ** 2 + (g.Z + 0.5 - cz) ** 2 <= 8.4 ** 2) & (g.Y < 48)
        g.paint(m & (g.Y < 6), CHOC)
        g.paint(m & (g.Y == 6), MILK)
        g.paint(m & (g.Y >= 6) & (g.Y % 8 == 3), lt(CREAM))
        speckle_light(g, m & g.is_(CREAM), CREAM, 0.05, seed=px)
        ring(g, px, cz, 9.4, 0, 44, 48, CREAM)
        cones.append(g.stepped_frustum(px, cz, 9.4, 0.7, 48, 62, cap[0]))
    for c in cones:
        stripe(g, c, cap, g.Y + (g.X + g.Z) // 3, band=3)
    # lintel with a rounded passage
    g.chamfer_box(cx - 20, 30, 4, cx + 20, 48, 16, CREAM, corner=2)
    dx = (g.X + 0.5 - cx) / 12.0
    pas = (np.abs(g.X + 0.5 - cx) <= 12) & (g.Y < 30)
    arch = (dx ** 2 + ((g.Y + 0.5 - 30) / 9.0) ** 2 <= 1.0) & (g.Y >= 30)
    g.fill((pas | arch) & (g.Z >= 0) & (g.Z < D), None)
    lint = g.is_(CREAM) & (g.X > cx - 20) & (g.X < cx + 20) & (g.Y >= 30)
    g.paint(lint & (g.Y >= 46), cap[0])
    g.paint(lint & (g.Y % 8 == 3), lt(CREAM))
    g.box(cx - 3, 48, cz - 1, cx + 3, 50, cz + 1, MILK)
    g.box(cx, 62, cz, cx + 1, 68, cz + 1, CHOC) if False else None
    g.box(cx - 20, 62, cz, cx - 19, 68, cz + 1, CHOC)
    g.box(cx - 19, 64, cz, cx - 14, 68, cz + 1, LEMON)
    g.box(cx + 20, 62, cz, cx + 21, 68, cz + 1, CHOC)
    g.box(cx + 21, 64, cz, cx + 26, 68, cz + 1, LEMON)
