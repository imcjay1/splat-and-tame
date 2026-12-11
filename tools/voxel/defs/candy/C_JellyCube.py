"""Jelly mould: a wobbly jelly, shoulder stepped in at the top, with a glossy top face, a cream topping and a cherry.
M 7 studs, L 11. Three Glass jellies: A strawberry (jelly), B lime (jelly_lime), C blueberry (jelly_blue).
Anchor = centre of the base. (The preview renderer shows Glass as opaque.)"""
from _helpers_candy import *

JELLY_ROLE = {"A": JELLY, "B": JELLY_LIME, "C": JELLY_BLUE}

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
    role = JELLY_ROLE[k]
    top = H - 6                                    # room above for the cream and the cherry
    g.box(0, 0, 0, W, 2, D, CREAM)
    g.chamfer_box(1, 2, 1, W - 1, top, D - 1, role, corner=1, top=1)
    # cream topping (two stepped layers) and a cherry
    cx, cz = W // 2, D // 2
    rr = 3 if W < 18 else 5
    g.chamfer_box(cx - rr, top, cz - rr, cx + rr, top + 2, cz + rr, CREAM, corner=1)
    g.box(cx - 1, top + 2, cz - 1, cx + 1, top + 4, cz + 1, "berry")
