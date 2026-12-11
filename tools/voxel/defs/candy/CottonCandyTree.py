"""Cotton candy tree: a striped paper cone for a trunk with a puffy spun-sugar canopy. M about 20 studs wide x 10,
L about 16 x 31. Replaces the Puffmeadow puff tree. Variants A pastel with a blue streak, B full area colour, C contrast colour with periwinkle.
Anchor = cone base centre."""
from _helpers_candy import *

SIZES = {"M": dict(W=26, H=42, cone=11, r0=2, r1=4, R=8,
                   blobs=((0, 4, 0, 1.0), (6, -1, 1, 0.8), (-6, 0, -1, 0.78), (1, 0, -6, 0.7), (-1, 1, 6, 0.7))),
         "L": dict(W=34, H=58, cone=15, r0=3, r1=6, R=9.6,
                   blobs=((0, 6, 0, 1.0), (7, -1, 2, 0.8), (-7, 0, -2, 0.78), (1, 0, -7, 0.7)))}
# (floss colour, streak colour): A area pastel with a blue streak, B the area's full colour with its contrast, C the contrast
# colour (pink / blue / yellow by area) with periwinkle
LOOKS = {"A": (ICING, "leaf_alt"), "B": (PINK, "leaf_alt"), "C": ("leaf_alt", BLUE)}

META = {
    "name": "C_CottonCandyTree",
    "category": "foliage",
    "tags": ["candy", "tree", "decor", "solid-trunk"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: (SIZES[p["size"]]["W"], SIZES[p["size"]]["H"], SIZES[p["size"]]["W"]),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in SIZES for k in LOOKS},
}


def build(g, ctx):
    W, H, D = g.shape
    S = SIZES[ctx.params["size"]]
    fluff, streak = LOOKS[ctx.params["look"]]
    cx, cz = W // 2, D // 2
    # cone trunk, widening upward, striped round the sides
    cone = g.stepped_frustum(cx, cz, S["r0"], S["r1"], 1, S["cone"], CREAM)
    ang = np.arctan2(g.Z + 0.5 - cz, g.X + 0.5 - cx)
    band = (np.floor((ang / np.pi + 1) * 4).astype(int)) % 2
    g.paint(cone & (band == 1), lt(PINK))
    disc(g, cx, cz, S["r0"] + 3, 0, 1, CREAM)
    mound = disc(g, cx, cz, S["r0"] + 1, 1, 2, CREAM)
    sprinkles(g, mound, [PINK, MINT, LEMON, LILAC], chance=0.1)
    # canopy: a big puff on top and puffs round it, each lumpy; the lowest sit just above the cone
    top = S["cone"] + S["R"]
    puff = np.zeros(g.shape, bool)
    for i, (dx, dy, dz, k) in enumerate(S["blobs"]):
        R = S["R"] * k
        puff |= g.ellipsoid(cx + dx, top + dy, cz + dz, R, R * 0.9, R, None, wobble=0.0,
                            seed=ctx.seed + i * 7)
    g.fill(puff & ~cone & (g.Y >= S["cone"] - 1), fluff)
    # full-colour floss: the base tone, a darker underside, then streaks and sugar flecks
    g.paint(g.is_(fluff) & (g.Y < top - S["R"] * 0.5), sh(fluff))
    n = noise.value3d(g.shape, 3.0, g.seed + 11, octaves=2)
    g.paint(g.is_any(fluff, sh(fluff), lt(fluff)) & (n > 0.76), streak)
    g.paint(g.is_any(fluff, sh(fluff), lt(fluff)) & (n < 0.04), CREAM)
