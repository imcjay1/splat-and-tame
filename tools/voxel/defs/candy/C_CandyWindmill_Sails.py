"""Sails of the candy windmill: four wafer arms each carrying a peppermint-swirl panel, 24 studs across and 2 deep, a separate
part so World can spin it. The grid is square with the hub at its centre, so the mesh pivot (bottom centre) is NOT the spin axis:
spin about the hub, 12 studs up from the pivot, axis Z. Variants A pink, B mint, C lemon. Anchor = bottom centre."""
from _helpers_candy import *

PANEL = {"A": PINK, "B": MINT, "C": LEMON}

META = {
    "name": "C_CandyWindmill_Sails",
    "category": "prop",
    "tags": ["candy", "windmill", "spin", "floating"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (48, 48, 4),
    "budget": 1500,
    "variants": {"A": {}, "B": {}, "C": {}},
    "sockets": {"spinAxis": {"hubCentreStuds": [0, 12, 0], "axis": "Z", "note": "rotate about the hub, not the pivot"}},
}


def build(g, ctx):
    W, H, D = g.shape
    c = 24
    role = PANEL[ctx.params["variant"]]
    dx, dy = g.X + 0.5 - c, g.Y + 0.5 - c
    for k in range(4):
        u = (dx, dy, -dx, -dy)[k]
        v = (dy, -dx, -dy, dx)[k]
        stick = (u > 2) & (u <= 23) & (np.abs(v) <= 1.0) & (g.Z >= 1) & (g.Z < 3)
        panel = (u > 6) & (u <= 22) & (v > 1.0) & (v <= 8) & (g.Z >= 1) & (g.Z < 3)
        g.fill(stick, WAFER)
        g.fill(panel, role)
        g.paint(panel & (((u + v) // 3).astype(int) % 2 == 1), CREAM)
        g.paint(panel & ((u > 21) | (v > 7)), sh(role))
    g.fill((dx * dx + dy * dy <= 4.0 ** 2) & (g.Z < 4), "gold")
    g.paint((dx * dx + dy * dy <= 2.0 ** 2) & (g.Z == 0), "gold.light")
