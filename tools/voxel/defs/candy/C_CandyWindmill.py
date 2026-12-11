"""Candy windmill body, a Sugar Shelf hero: a striped sugar-cane tower with a gallery, a gumdrop cap, door and windows, and a
gold hub on the front (-Z) for the sails (C_CandyWindmill_Sails, a separate part that World spins). 18 studs wide, 25 tall.
Variants A pink stripes, B mint, C lemon. Anchor = base centre. Hub socket: 0 studs across, 15 studs up, 8.5 studs forward."""
from _helpers_candy import *

LOOK = {"A": dict(stripe=PINK, cap=LILAC), "B": dict(stripe=MINT, cap=PINK), "C": dict(stripe=LEMON, cap=MINT)}

META = {
    "name": "C_CandyWindmill",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid", "windmill"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (36, 52, 36),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
    "sockets": {"sailHub": {"studs": [0, 15, -8.5], "note": "spin C_CandyWindmill_Sails about its own hub (axis Z) here"}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    cx = cz = W // 2
    g.chamfer_box(2, 0, 2, W - 2, 3, D - 2, CREAM, corner=3)
    tw = g.stepped_frustum(cx, cz, 12, 7.5, 3, 38, CREAM)
    stripe(g, tw, [L["stripe"], CREAM], g.Y + (g.X + g.Z) // 2, band=4)
    g.paint(tw & (g.Y < 5), sh(CREAM))
    # gallery ring and cap
    ring(g, cx, cz, 11.2, 0, 22, 24, CREAM)
    ring(g, cx, cz, 11.2, 10.0, 24, 26, "gold")
    ring(g, cx, cz, 9.6, 0, 36, 39, CREAM)
    cap = dome(g, cx, 38, cz, 9.4, 11, L["cap"])
    g.paint(cap & g.exposed_top(), lt(L["cap"]))
    g.box(cx, 49, cz, cx + 1, 52, cz + 1, "gold")
    # door and windows (front, -Z)
    zf = cz - 12
    g.box(cx - 3, 3, zf - 1, cx + 3, 13, zf + 2, None)
    g.box(cx - 3, 3, zf + 1, cx + 3, 11, zf + 2, CHOC)
    g.box(cx - 2, 11, zf + 1, cx + 2, 13, zf + 2, CHOC)
    g.box(cx - 4, 3, zf - 1, cx - 3, 14, zf + 2, CREAM)
    g.box(cx + 3, 3, zf - 1, cx + 4, 14, zf + 2, CREAM)
    g.box(cx - 4, 14, zf - 1, cx + 4, 15, zf + 2, CREAM)
    g.set(cx + 1, 7, zf, "gold")
    for (wx, wy) in ((cx - 2, 28),):
        g.box(wx, wy, cz - 9, wx + 4, wy + 6, cz - 7, CHOC)
        g.box(wx - 1, wy - 1, cz - 9, wx + 5, wy, cz - 7, CREAM)
    for (wx, wz) in ((cx + 8, cz), (cx - 10, cz)):
        g.box(wx, 14, wz - 2, wx + 2, 20, wz + 2, CHOC)
    # hub on the front
    g.cylinder(cx, 0, 0, 0, 0, None) if False else None
    g.box(cx - 3, 28, cz - 11, cx + 3, 34, cz - 8, "gold") if False else None
    hub = ((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - 30) ** 2 <= 3.6 ** 2) & (g.Z >= cz - 11) & (g.Z < cz - 7)
    g.fill(hub, "gold")
    g.paint(hub & (g.Z < cz - 10), "gold.light")
    sprinkles(g, g.is_(CREAM) & (g.Y < 3), [PINK, MINT, LEMON, LILAC], chance=0.06)
