"""Wafer castle, a Sugar Shelf hero: a layered wafer-and-cream keep with chocolate door and slit windows, four corner turrets
and a tall central tower, striped candy roofs and a flag. 24 studs wide, about 35 tall. Variants A pink roofs, B lilac, C lemon.
Anchor = base centre."""
from _helpers_candy import *

ROOF = {"A": [PINK, CREAM], "B": [LILAC, CREAM], "C": [LEMON, CREAM]}

META = {
    "name": "C_WaferCastle",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (48, 76, 48),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def tower(g, x0, z0, w, y0, y1, roof_h, roof):
    g.box(x0, y0, z0, x0 + w, y1, z0 + w, WAFER)
    for (a, b) in ((x0, z0), (x0 + w - 2, z0), (x0, z0 + w - 2), (x0 + w - 2, z0 + w - 2)):   # merlons
        g.box(a, y1, b, a + 2, y1 + 2, b + 2, WAFER)
    g.chamfer_box(x0 - 1, y1 - 2, z0 - 1, x0 + w + 1, y1, z0 + w + 1, CREAM, corner=1)
    r = w / 2 + 1.5
    cone = g.stepped_frustum(x0 + w // 2, z0 + w // 2, r, 0.6, y1 + 2, y1 + 2 + roof_h, roof[0])
    return cone


def build(g, ctx):
    W, H, D = g.shape
    roof = ROOF[ctx.params["variant"]]
    cx = cz = W // 2
    # keep
    g.box(cx - 14, 0, cz - 14, cx + 14, 30, cz + 14, WAFER)
    for x in range(cx - 14, cx + 14, 4):
        for z in (cz - 14, cz + 12):
            g.box(x, 30, z, x + 2, 32, z + 2, WAFER)
    for z in range(cz - 14, cz + 14, 4):
        for x in (cx - 14, cx + 12):
            g.box(x, 30, z, x + 2, 32, z + 2, WAFER)
    cones = []
    for sx in (-1, 1):
        for sz in (-1, 1):
            cones.append(tower(g, cx + (sx * 18) - 4, cz + (sz * 18) - 4, 8, 0, 40, 12, roof))
    cones.append(tower(g, cx - 7, cz - 7, 14, 30, 52, 16, roof))
    # wafer layers: cream filling bands, chocolate coat at the foot
    wafer_all = g.is_(WAFER)
    g.paint(wafer_all & (g.Y % 6 >= 4), CREAM)
    g.paint(wafer_all & (g.Y % 6 == 0) & (g.Y > 0), sh(WAFER))
    g.paint(wafer_all & (g.Y < 4), CHOC)
    for c in cones:
        stripe(g, c, roof, g.Y + (g.X + g.Z) // 3, band=3)
    # front door: chocolate with a cream frame, and slit windows
    zf = cz - 14
    g.box(cx - 4, 0, zf, cx + 4, 14, zf + 3, None)
    g.box(cx - 4, 0, zf + 2, cx + 4, 12, zf + 3, CHOC)
    g.box(cx - 3, 12, zf + 2, cx + 3, 14, zf + 3, CHOC)
    g.box(cx - 5, 0, zf - 1, cx - 4, 15, zf + 3, CREAM)
    g.box(cx + 4, 0, zf - 1, cx + 5, 15, zf + 3, CREAM)
    g.box(cx - 5, 15, zf - 1, cx + 5, 16, zf + 3, CREAM)
    g.paint(g.is_(CHOC) & (g.Z == zf + 2) & (g.X % 2 == 0), MILK)
    for wx in (cx - 10, cx + 8):
        g.box(wx, 16, zf, wx + 2, 24, zf + 2, CHOC)
    for wx in (cx - 3, cx + 1):
        g.box(wx, 38, cz - 7, wx + 2, 46, cz - 5, CHOC)
    # flag
    g.box(cx, 70, cz, cx + 1, 76, cz + 1, CHOC)
    g.box(cx + 1, 72, cz, cx + 6, 76, cz + 1, LEMON)
