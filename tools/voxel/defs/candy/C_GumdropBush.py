"""Gumdrop bush: a heap of sugar-crusted gumdrops in two or three colours, the candy answer to a bush. Anchor =
heap centre. Variants A pink/lemon/mint, B all mint and cream, C lilac/blue/pink. S is a 5 stud heap, M 8 studs,
L (the Gumdrop Garden set-piece heap) 12 studs wide and 8 tall."""
from _helpers_candy import *

# (x, z, radius, role index, lift) per size; drops are tall rounded domes, a few sit on top of others
HEAPS = {
    "S": (16, 12, [(5, 8, 4, 0, 0), (11, 7, 4, 1, 0), (8, 8, 3, 2, 4)]),
    "M": (24, 18, [(7, 9, 6, 0, 0), (17, 8, 5, 1, 0), (12, 17, 5, 2, 0), (11, 10, 4, 1, 6)]),
    "L": (36, 26, [(10, 12, 8, 0, 0), (26, 11, 6, 1, 0), (17, 24, 6, 2, 0)]),
}
LOOKS = {"A": [PINK, LEMON, MINT], "B": [MINT, CREAM, lt(MINT)], "C": [LILAC, BLUE, PINK]}

META = {
    "name": "C_GumdropBush",
    "category": "foliage",
    "tags": ["candy", "bush", "decor", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: (HEAPS[p["size"]][0], HEAPS[p["size"]][1],
                             HEAPS[p["size"]][0]),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in HEAPS for k in LOOKS},
}


def build(g, ctx):
    W, H, D = g.shape
    _, _, drops = HEAPS[ctx.params["size"]]
    roles = LOOKS[ctx.params["look"]]
    # draw small ones last so they sit in front; big ones first
    for (x, z, r, i, lift) in sorted(drops, key=lambda d: d[4]):
        role = roles[i % len(roles)]
        # gumdrop: straight-ish sides low down, domed top (ellipsoid centred low, taller than wide)
        odome(g, x, lift, z, r, r * 1.3, role, q=2 if r <= 4 else (4 if r < 8 else 6))
    for role in set(roles):
        m = g.is_(role)
        g.paint(g.exposed_top() & m, lt(role))                      # sheen on top
        speckle_light(g, m, role, 0.10, seed=3)                     # sugar crystals, same hue only
