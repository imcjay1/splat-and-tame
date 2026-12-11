"""Chocolate rocks: broken bar chunks stacked and tilted into rock shapes, with the bar's square grooves on the tops.
S 6 studs, M 10, L 16 wide. Variants A dark, B milk with a cream drizzle, C dark with pink icing on top and sprinkles.
Anchor = base centre."""
from _helpers_candy import *

# lumps: (x0, z0, x1, z1, y0, y1) in voxels
LUMPS = {
    "S": ((12, 10), [(1, 1, 10, 8, 0, 4), (3, 2, 8, 6, 4, 7)]),
    "M": ((22, 18), [(1, 2, 14, 14, 0, 6), (12, 6, 21, 16, 0, 5), (3, 4, 11, 11, 6, 11), (13, 8, 19, 14, 5, 8)]),
    "L": ((34, 26), [(1, 2, 20, 22, 0, 8), (17, 7, 33, 24, 0, 7), (3, 4, 15, 17, 8, 15), (19, 9, 30, 21, 7, 12),
                     (6, 7, 13, 14, 15, 20), (22, 12, 28, 18, 12, 15)]),
}

META = {
    "name": "C_ChocolateRock",
    "category": "rock",
    "tags": ["candy", "rock", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: (LUMPS[p["size"]][0][0], {"S": 8, "M": 12, "L": 21}[p["size"]], LUMPS[p["size"]][0][1]),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in LUMPS for k in "ABC"},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["look"]
    body = MILK if k == "B" else CHOC
    for (x0, z0, x1, z1, y0, y1) in LUMPS[ctx.params["size"]][1]:
        g.chamfer_box(x0, y0, z0, x1, y1, z1, body, corner=2 if (x1 - x0) > 9 else 1, top=1 if y1 - y0 > 3 else 0)
    m = g.is_(body)
    top = g.exposed_top() & m
    # the bar's grooves, painted flush so they cost no triangles
    g.paint(top & (((g.X % 5) == 0) | ((g.Z % 5) == 0)), sh(body))
    g.paint(top & ~(((g.X % 5) == 0) | ((g.Z % 5) == 0)), lt(body))
    g.paint(m & (g.Y == 0), sh(body))
    if k == "B":
        n = noise.value2d(W, D, 4.0, g.seed + 3)
        g.paint(top & (n[:, None, :].repeat(H, 1) > 0.66) & ((g.X + g.Z) % 4 < 2), CREAM)
    if k == "C":
        g.grass_cap(ICING, depth=1, drip=3, drip_chance=0.5, under=(body, sh(body), lt(body)), light_chance=0.1,
                    shade_chance=0.0)
        sprinkles(g, g.is_any(ICING, lt(ICING)), [MINT, LEMON, LILAC, CREAM], chance=0.07)
