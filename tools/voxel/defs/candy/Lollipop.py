"""Lollipops: a swirled hard-candy disc on a paper stick, standing in a little sugar mound. Sizes M (12 studs tall),
L (24 studs), XL (30 studs, the spire lollipops of Lollipop Spires). The disc faces the front (-Z) and is 2 studs
deep; yaw it in 90 degree steps. Anchor = stick base centre.
Variants: A round pink swirl, B round mint swirl with a bow, C tall oval lilac swirl."""
from _helpers_candy import *

SIZES = {"M": dict(r=7, h=24, stick=3, thick=4, W=16),
         "L": dict(r=12, h=46, stick=6, thick=6, W=28),
         "XL": dict(r=15, h=60, stick=6, thick=8, W=34)}
LOOKS = {
    "A": dict(roles=[PINK, CREAM], rim=PINK, arms=1, band=3.0, ry=1.0, bow=None),
    "B": dict(roles=[MINT, CREAM], rim=MINT, arms=2, band=3.4, ry=1.0, bow=LILAC),
    "C": dict(roles=[LILAC, CREAM, BLUE, CREAM], rim=LILAC, arms=1, band=3.6, ry=1.22, bow=None),
}

META = {
    "name": "C_Lollipop",
    "category": "foliage",
    "tags": ["candy", "tree", "decor", "solid-trunk"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: (SIZES[p["size"]]["W"], SIZES[p["size"]]["h"] + 2, SIZES[p["size"]]["W"] // 2 if p["size"] != "M" else 8),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in ("M", "L", "XL") for k in ("A", "B", "C")
                 if not (s == "XL" and k == "C")},
}


def build(g, ctx):
    W, H, D = g.shape
    S, L = SIZES[ctx.params["size"]], LOOKS[ctx.params["look"]]
    cx, cz = W // 2, D // 2
    r, st, th = S["r"], S["stick"], S["thick"]
    ry = r * L["ry"]
    # sugar mound at the foot, so the stick is planted rather than poking out of the floor
    mr = st + 3 if S["h"] < 40 else st + 4
    mound = disc(g, cx, cz, mr, 0, 1, CREAM) | disc(g, cx, cz, mr - 2, 1, 2, CREAM)
    # stick: squared with cut corners, shaded in twisted bands
    g.chamfer_box(cx - st // 2, 1, cz - st // 2, cx + st // 2, H - 1, cz + st // 2, CREAM, corner=1 if st > 2 else 0)
    stripe(g, g.is_(CREAM) & (g.Y > 1), [CREAM, lt(PINK)], g.Y + g.X, band=3)
    sprinkles(g, mound, [PINK, MINT, LEMON, LILAC], chance=0.07)
    # disc centre height: sits on the stick top, the stick runs up into it
    cy = H - 1 - ry
    # swirl disc (ellipse for the oval look), thick deep, centred on z
    dx, dy = (g.X + 0.5 - cx) / r, (g.Y + 0.5 - cy) / ry
    d = np.sqrt(dx * dx + dy * dy) * r
    z0 = cz - th // 2
    m = (d <= r) & (g.Z >= z0) & (g.Z < z0 + th)
    ang = np.arctan2(dy, dx) / (2 * np.pi)
    s = np.floor(ang * L["arms"] * len(L["roles"]) + d / (r / L['band'])).astype(int)
    for i, role in enumerate(L["roles"]):
        g.fill(m & (s % len(L["roles"]) == i), role)
    # edge: the outer ring is one solid colour and the back/front outermost layer steps in by one (domed lens)
    edge = m & (d > r - 1.3)
    g.fill(edge, L["rim"])
    lens = (d > r - 2.6) & (g.Z.astype(int) % max(1, th - 1) == 0) & m  # top/bottom face layer
    g.fill(m & (g.Z == z0) & (d > r - 1.8), L["rim"])
    g.fill(m & (g.Z == z0 + th - 1) & (d > r - 1.8), L["rim"])
    # hot spot: a light dab top left
    hot = m & (g.Z == z0) & (np.abs(dx * r + r * 0.45) < 1.6) & (np.abs(dy * ry - ry * 0.55) < 1.2)
    g.paint(hot & g.is_(L["rim"]), lt(L["rim"]))
    if L["bow"]:
        # ribbon bow tied round the stick: two wings that touch a centre knot
        by = int(S["h"] * 0.30)
        b = L["bow"]
        for sgn in (-1, 1):
            x0 = cx + (st // 2 if sgn > 0 else -st // 2 - 4)
            g.box(x0, by, cz - 1, x0 + 4, by + 3, cz + 1, lt(b))
            x1 = cx + (st // 2 + 4 if sgn > 0 else -st // 2 - 6)
            g.box(x1, by - 1, cz - 1, x1 + 2, by + 4, cz + 1, b)
        g.box(cx - st // 2, by, cz - st // 2 - 1, cx + st // 2, by + 3, cz + st // 2 + 1, b)
