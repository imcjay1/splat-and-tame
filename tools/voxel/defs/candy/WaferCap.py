"""Wafer and biscuit cliff cap: a slab that crowns a cliff edge and overhangs the face by one stud. 16 studs long,
chains end to end (closed +X / -X); the front (-Z) is the visible lip, the back sits on the cliff top.
Variants A waffle wafer, B biscuit with crumbs and chips, C wafer with a pink icing stripe. Anchor = centre."""
from _helpers_candy import *

META = {
    "name": "C_WaferCap",
    "category": "tile",
    "tags": ["candy", "rim", "cap", "tileable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (32, 6, 16),
    "ground_y": 6,
    "closed": ["+x", "-x"],
    "preview_tile": (3, 1),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    base = BISCUIT if v == "B" else WAFER
    g.box(0, 2, 0, W, 6, D, base)
    # the lip: crumbled bottom edge, notches repeat across the tile so chained caps line up
    g.box(0, 0, 3, W, 2, D, base)
    n = noise.value2d(W, 1, 3.0, g.seed + 3, period=W)[:, 0]
    for x in range(W):
        depth = int(n[x] * 3)
        g.box(x, 1, 0, x + 1, 2, depth, base)
    g.paint(g.is_(base) & (g.Y < 2), sh(base))
    top = g.Y == 5
    if v == "B":
        g.patches(top, lt(base), scale=4, threshold=0.5, period=W)
        for x, z in ((5, 4), (14, 9), (24, 5), (28, 12), (9, 12), (19, 13)):
            g.box(x, 5, z, x + 2, 6, z + 2, CHOC)
            g.paint((g.X == x) & (g.Z == z) & (g.Y == 5), MILK)
    else:
        grid = (g.X % 4 == 0) | (g.Z % 4 == 0)
        g.paint(top & grid, sh(base))
        g.paint(top & ~grid, lt(base))
        g.paint((g.Z < 3) & (g.Y.astype(int) % 2 == 0) & (g.X % 4 == 0) & (g.Y > 1) & (g.Y < 5), sh(base))
    if v == "C":
        g.box(0, 4, 0, W, 6, 2, PINK)
        g.paint(g.is_(PINK) & (g.Y == 5), lt(PINK))
        for x in range(1, W, 3):
            if n[x] > 0.35:
                g.box(x, 2, 0, x + 2, 4, 2, PINK)
