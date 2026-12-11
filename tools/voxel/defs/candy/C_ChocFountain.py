"""Chocolate fountain, a Sugar Shelf hero: three gold basins on a cream pillar, sauce brimming and curtaining over each rim,
fruit and sweets round the lowest rim. 19 studs wide, about 30 tall. Variants A chocolate, B strawberry, C mint.
Anchor = base centre."""
from _helpers_candy import *

SAUCE = {"A": (CHOC, MILK), "B": (PINK, "leaf"), "C": (MINT, "roof")}

META = {
    "name": "C_ChocFountain",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (40, 66, 40),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}

BASINS = [(18, 0, 4), (12, 22, 4), (7, 40, 4)]     # (radius, y, rim height)


def build(g, ctx):
    W, H, D = g.shape
    cx = cz = W // 2
    s1, s2 = SAUCE[ctx.params["variant"]]
    rng = ctx.rng
    for i, (R, y, rh) in enumerate(BASINS):
        disc(g, cx, cz, R, y, y + 2, "gold")
        ring(g, cx, cz, R, R - 1.6, y, y + rh + 1, "gold")
        disc(g, cx, cz, R - 1.6, y + 2, y + rh, s1)
        g.paint(g.exposed_top() & g.is_(s1), s2)
        if i < len(BASINS) - 1:
            nxt = BASINS[i + 1]
            disc(g, cx, cz, 3.2, y + 2, nxt[1] + 2, CREAM)                      # pillar to the next basin
            # sauce curtains over the rim down toward the basin below
            n = 12 if i == 0 else 9
            for k in range(n):
                a = 2 * np.pi * k / n + 0.3 * i
                px, pz = int(cx + (R - 0.2) * np.cos(a)), int(cz + (R - 0.2) * np.sin(a))
                ln = int(rng.integers(6, 12)) if i else int(rng.integers(8, 16))
                g.box(px - 1, y + 3 - 0 - ln + 2, pz - 1, px + 1, y + rh, pz + 1, s1)
    # lowest-level treats: fruit balls along the front of the bottom rim
    for k, role in enumerate((PINK, "berry", LEMON, MINT, ORANGE, LILAC, PINK, "berry")):
        a = np.pi * (0.1 + 0.8 * k / 7) + np.pi        # front half (-Z)
        ball(g, cx + 18.4 * np.cos(a), 5.5, cz + 18.4 * np.sin(a), 2.4, role)
    # top spout
    disc(g, cx, cz, 2.2, 40 + 2, 56, CREAM)
    ball(g, cx, 58, cz, 4.2, s1)
    g.paint(g.exposed_top() & g.is_(s1), s2)
    ball(g, cx, 63, cz, 2.2, s1)
    g.paint(g.is_("gold") & g.exposed_top(), "gold.light")
