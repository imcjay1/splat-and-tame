"""Cotton candy tree: a striped paper cone for a trunk with a puffy spun-sugar canopy. M about 20 studs wide x 10,
L about 16 x 31. Replaces the Puffmeadow puff tree. Variants A pink, B mint, C lilac with a blue streak.
Anchor = cone base centre."""
from _helpers_candy import *

SIZES = {"M": dict(W=26, H=42, cone=11, r0=2, r1=4, R=8,
                   blobs=((0, 4, 0, 1.0), (6, -1, 1, 0.8), (-6, 0, -1, 0.78), (1, 0, -6, 0.7), (-1, 1, 6, 0.7))),
         "L": dict(W=34, H=58, cone=15, r0=3, r1=6, R=9.6,
                   blobs=((0, 6, 0, 1.0), (7, -1, 2, 0.8), (-7, 0, -2, 0.78), (1, 0, -7, 0.7)))}
LOOKS = {"A": (ICING, PINK), "B": (MINT, MINT), "C": (LILAC, BLUE)}

META = {
    "name": "C_CottonCandyTree",
    "category": "foliage",
    "tags": ["candy", "tree", "decor", "solid-trunk"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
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
    body = lt(fluff)
    # body is the light tone; the base tone only on the underside so the shading stays soft and pastel
    g.paint(g.is_(fluff), body)
    g.paint(g.is_(body) & (g.Y < top - S["R"] * 0.35), fluff)
    g.paint(g.exposed_top() & g.is_(body), lt(body) if body != "x" else body)
    n = noise.value3d(g.shape, 3.0, g.seed + 11, octaves=2)
    streak_c = streak if streak != fluff else MINT
    g.paint(g.is_(body) & (n > 0.74), streak_c if streak_c != MINT else lt(streak_c))
    g.paint(g.is_any(body, fluff) & (n < 0.1), CREAM)
