"""Gumdrop tower, a Sugar Shelf hero: six sugar-crusted gumdrops stacked small on large, each a different colour and
nudged off axis so it reads as a wobbly pile. 18 studs wide, about 29 tall. Variants A to C change the colour order.
Anchor = base centre."""
from _helpers_candy import *

ROLES = {"A": [PINK, MINT, LEMON, LILAC, ORANGE, PINK], "B": [LILAC, LEMON, MINT, PINK, BLUE, LEMON],
         "C": [MINT, PINK, LILAC, ORANGE, LEMON, MINT]}
DROPS = [(15, 15, 0, 0, 0), (12.5, 14, 1, 0, 13), (10.5, 13, -1, 1, 25), (8.5, 11, 1, -1, 36), (6.5, 9, 0, 1, 45),
         (3.5, 6, 0, 0, 52)]   # (r, h, ox, oz, y0)

META = {
    "name": "C_GumdropTower",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (36, 62, 36),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    cx = cz = W // 2
    roles = ROLES[ctx.params["variant"]]
    for (r, h, ox, oz, y0), role in zip(DROPS, roles):
        m = dome(g, cx + ox, y0, cz + oz, r, h, role, q=2)
        own = m & g.is_(role)
        g.paint(own & g.exposed_top(), lt(role))
        g.paint(own & (g.Y < y0 + 2), sh(role))
        speckle_light(g, own, role, 0.10, seed=y0)
        g.speckle(own & g.exposed_side(), CREAM, 0.05, seed=y0 + 3)
