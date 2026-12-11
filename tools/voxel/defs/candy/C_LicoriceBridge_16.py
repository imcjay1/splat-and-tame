"""Licorice bridge segment: 16 studs long x 8 wide, deck top 2 studs, the same joints as B_Bridge_16 (a half post at each end,
so neighbours make one whole post on the joint; run along X, rotate 90 degrees for Z). A licorice rails on striped candy-cane
posts over a wafer deck, B pink licorice twist, C candy rope bridge (thin wafer planks, sagging striped ropes). Anchor = centre
of the footprint at the deck underside; front is -Z."""
from _helpers_candy import *

L, WID, DECK = 32, 16, 4
LOOK = {"A": dict(rope=[LIC, "grass.dark"], post=["grass", CREAM], deck=WAFER),
        "B": dict(rope=[PINK, CREAM], post=[PINK, CREAM], deck=WAFER),
        "C": dict(rope=[LEMON, CREAM], post=[MINT, CREAM], deck=LEMON)}

META = {
    "name": "C_LicoriceBridge_16",
    "category": "prop",
    "tags": ["candy", "bridge", "walkable", "floating"],
    "island": "candy",
    "size": (32, 14, 16), "ground_y": 4,
    "islands": ISLANDS,
    "budget": 1400,
    "variants": {"A": {}, "B": {}, "C": {}},
    "sockets": {"deckTopStuds": 2, "lengthStuds": 16, "widthStuds": 8, "joint": "x faces, whole post across the joint"},
}


def rope(g, x0, x1, y0, y1, z0, z1, roles):
    g.box(x0, y0, z0, x1, y1, z1, roles[0])
    m = (g.X >= x0) & (g.X < x1) & (g.Y >= y0) & (g.Y < y1) & (g.Z >= z0) & (g.Z < z1)
    g.paint(m & (((g.X // 2) + g.Y) % 2 == 1), roles[1])


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    L_ = LOOK[v]
    deck = L_["deck"]
    if v == "C":
        for z0 in (2, 12):
            rope(g, 0, L, 2, 4, z0, z0 + 2, L_["rope"])
        for x in range(1, L, 4):
            g.box(x, 3, 2, x + 3, DECK, D - 2, deck)
        g.paint(g.is_(deck) & (((g.X - 1) // 4) % 2 == 1), lt(deck))
    else:
        for z0 in (1, 11):
            g.box(0, 0, z0, L, 2, z0 + 4, CHOC)
        g.box(0, 2, 0, L, DECK, D, deck)
        g.paint(g.is_(deck) & (g.Y == DECK - 1) & (((g.X) // 3) % 2 == 1), lt(deck))
        g.paint(g.is_(deck) & (g.X % 3 == 0) & (g.Y == DECK - 1), sh(deck))
    for z0 in (0, 12):
        for x0 in (0, L - 2):
            g.box(x0, DECK, z0, x0 + 2, 11, z0 + 4, L_["post"][0])
            g.paint(g.X >= x0, L_["post"][0]) if False else None
            m = (g.X >= x0) & (g.X < x0 + 2) & (g.Y >= DECK) & (g.Y < 11) & (g.Z >= z0) & (g.Z < z0 + 4)
            g.paint(m & (((g.Y + g.Z) // 2) % 2 == 1), L_["post"][1])
            g.box(x0, 11, z0, x0 + 2, 12, z0 + 4, "gold.light" if v != "A" else "gold")
        for x in range(2, L - 2):
            t = (x + 0.5 - L / 2) / (L / 2 - 2)
            y = 9 - int(round(2.0 * (1 - t * t)))
            rope(g, x, x + 1, y, y + 2, z0 + 1, z0 + 3, L_["rope"])
            if (x - 2) % 6 == 3:
                g.box(x, DECK, z0 + 1, x + 1, y, z0 + 2, L_["post"][1])
