"""Sorbet mound: a terraced mound of pastel scoops in banded colours, the Sorbet Slopes. Five tiers, each a 4-stud-deep
ledge one stud high, so players can hop up it. Sprinkles on the ledges. 24 studs across, 8 tall. Variants A pink, lemon,
mint, lilac, B lilac, blue, pink. Anchor = base centre."""
from _helpers_candy import *

BANDS = {"A": [PINK, LEMON, MINT, LILAC, PINK], "B": [LILAC, BLUE, PINK, MINT, LILAC]}

META = {
    "name": "C_SorbetMound",
    "category": "cliff",
    "tags": ["candy", "slope", "walkable", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (48, 22, 40),
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    bands = BANDS[ctx.params["variant"]]
    for k, role in enumerate(bands):
        inset = k * 7
        y0, y1 = k * 4, k * 4 + 4
        g.chamfer_box(inset, y0, inset * 5 // 6, W - inset, y1, D - inset * 5 // 6, role, corner=3 - min(2, k // 2))
        # the ledge in front of the next tier is the top of this one: lighter
        top = g.is_(role) & (g.Y == y1 - 1)
        g.paint(top & g.exposed_top(), lt(role))
        g.paint(g.is_(role) & (g.Y == y0), sh(role))
    # a scoop on the summit with a wafer cone fan behind? keep it simple: a cherry and a cream puff
    sx, sz, sy = W // 2, D // 2, len(bands) * 4
    ball(g, sx, sy + 2, sz, 3.5, CREAM)
    ball(g, sx, sy + 5, sz, 2.3, lt(CREAM))
    ball(g, sx + 1, sy + 8, sz, 1.8, "roof.shade")
    sprinkles(g, g.solid, [CREAM, MINT, LEMON, PINK, LILAC], chance=0.05)
