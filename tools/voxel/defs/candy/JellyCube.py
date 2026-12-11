"""Jelly mould: a wobbly jelly, shoulder stepped in at the top, with a glossy top face, a cream topping and a cherry.
M 7 studs, L 11. Three jelly colours: A the area colour (strawberry on Sugar Shelf A), B blueberry, C orange.
Anchor = centre of the base. (Translucent jelly Glass roles are with the palette builder; until then these are opaque.)"""
from _helpers_candy import *

JELLY = {"A": PINK, "B": BLUE, "C": ORANGE}

META = {
    "name": "C_JellyCube",
    "category": "prop",
    "tags": ["candy", "decor", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: ((14, 16, 14) if p["size"] == "M" else (22, 24, 22)),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in ("M", "L") for k in "ABC"},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["look"]
    role = JELLY[k]
    top = H - 6                                    # room above for the cream and the cherry
    g.chamfer_box(0, 0, 0, W, 2, D, CREAM, corner=1)
    t = top
    g.chamfer_box(1, 2, 1, W - 1, t - 3, D - 1, role, corner=2)
    g.chamfer_box(2, t - 3, 2, W - 2, t - 1, D - 2, role, corner=2)
    g.chamfer_box(3, t - 1, 3, W - 3, t, D - 3, role, corner=1)
    # ribs: a one-voxel groove every fourth column on the two visible-heavy faces
    for x in range(3, W - 3, 4):
        g.box(x, 3, 1, x + 1, t - 3, 2, None)
    for z in range(3, D - 3, 4):
        g.box(1, 3, z, 2, t - 3, z + 1, None)
    g.paint(g.exposed_top() & g.is_(role), lt(role))
    g.paint(g.is_(role) & (g.Y < 4), sh(role))
    # a pale fruit cube sitting in the topping, cream and a cherry
    cx, cz = W // 2, D // 2
    rr = 3 if W < 18 else 5
    y = dollop(g, cx, t, cz, rr, CREAM, tip=False)
    g.box(cx - 1, y, cz - 1, cx + 1, y + 2, cz + 1, "roof.shade")
    g.set(cx, y + 2, cz, "roof.shade")
