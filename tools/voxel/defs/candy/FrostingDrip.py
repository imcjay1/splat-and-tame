"""Frosting drip rim: a thick icing sheet over a cliff top with drips running down the front face, the Frosting
Cliffs trim. 16 studs long and chains end to end; the face is -Z, hang it on the cliff edge. 7 studs tall.
Variants A pink, B cream, C mint with lemon sprinkles. Anchor = piece centre, top at 14 voxels."""
from _helpers_candy import *

LOOK = {"A": ICING, "B": CREAM, "C": lt(MINT)}
# long drips: (x, width, length) on top of a wavy skirt; x runs 2..30 so neighbouring pieces never collide
DRIPS = [(3, 4, 14), (13, 3, 10), (21, 5, 15), (28, 3, 9)]

META = {
    "name": "C_FrostingDrip",
    "category": "tile",
    "tags": ["candy", "rim", "cap", "tileable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (32, 14, 10),
    "ground_y": 14,
    "closed": ["+x", "-x"],
    "preview_tile": (3, 1),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    role = LOOK[ctx.params["variant"]]
    g.box(0, 10, 0, W, 14, D, role)                       # thick sheet over the cliff top
    # skirt down the face: a wavy lower edge from wrapped noise, so chained pieces meet
    n = noise.value2d(W, 1, 5.0, g.seed + 3, period=W)[:, 0]
    for x in range(W):
        ln = 2 + int(n[x] * 5)
        g.box(x, 10 - ln, 0, x + 1, 10, 3, role)
    for (x, w, ln) in DRIPS:
        y0 = 10 - ln
        g.box(x, y0 + 1, 0, x + w, 10, 3, role)
        g.box(x + 1, y0, 0, x + w - 1, y0 + 1, 3, role)    # rounded bead at the end
    g.paint(g.exposed_top() & g.is_(role), lt(role))
    g.paint(g.is_(role) & (g.Y == 10) & (g.Z < 4), sh(role))
    g.paint(g.is_(role) & (g.Z == 0) & (g.Y < 10) & ((g.X * 7 + g.Y * 3) % 11 == 0), lt(role))
    if ctx.params["variant"] == "C":
        sprinkles(g, g.is_(role), [LEMON, PINK, CREAM], chance=0.07)
    if ctx.params["variant"] == "A":
        sprinkles(g, g.is_(role), [MINT, LEMON, LILAC], chance=0.06)
    if ctx.params["variant"] == "B":
        sprinkles(g, g.is_(role), [PINK, MINT, LEMON], chance=0.05)
