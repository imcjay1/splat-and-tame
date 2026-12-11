"""Cookie stepping stones: round biscuits you can walk on, 8 studs across and 2 high. Variants A chocolate chip,
B pink iced with sprinkles, C jam thumbprint. Anchor = cookie centre; the walkable top is at 3 voxels."""
from _helpers_candy import *

META = {
    "name": "C_CookieStone",
    "category": "tile",
    "tags": ["candy", "ground", "walkable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (16, 4, 16),
    "ground_y": 3,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    c = W // 2
    g.cylinder(c, c, 7.2, 0, 1, BISCUIT)
    g.cylinder(c, c, 8.0, 1, 3, BISCUIT)
    g.cylinder(c, c, 7.2, 3 - 1, 3, BISCUIT)
    g.paint(g.is_(BISCUIT) & (g.Y == 0), sh(BISCUIT))
    top = (g.Y == 2) & g.solid
    inner = ((g.X + 0.5 - c) ** 2 + (g.Z + 0.5 - c) ** 2) <= 5.4 ** 2
    g.paint(top & ~inner, sh(BISCUIT))                      # baked edge
    g.patches(top & inner, lt(BISCUIT), scale=4, threshold=0.55)
    rng = ctx.rng
    if v == "A":
        for x, z in ((5, 6), (9, 4), (10, 9), (6, 10), (8, 7), (4, 8), (11, 6)):
            g.box(x, 2, z, x + 2, 3, z + 2, CHOC)
    if v == "B":
        g.cylinder(c, c, 6.4, 2, 3, PINK)
        g.paint(g.is_(PINK) & (g.Y == 2), lt(PINK))
        sprinkles(g, g.is_(lt(PINK)), [MINT, LEMON, LILAC, CREAM], chance=0.1)
    if v == "C":
        g.cylinder(c, c, 3.2, 2, 3, "roof.shade")
        g.cylinder(c, c, 2.0, 2, 3, PINK)
