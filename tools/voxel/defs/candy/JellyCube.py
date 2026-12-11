"""Jelly cube: a wobbly jelly mould, shoulder stepped in at the top, with a glossy top face. M 7 studs, L 11. Variants
A strawberry (pink), B lime (mint), C blueberry, a translucent Glass part with a lemon cube suspended in it.
Anchor = centre of the base."""
from _helpers_candy import *

META = {
    "name": "C_JellyCube",
    "category": "prop",
    "tags": ["candy", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: ((14, 16, 14) if p["size"] == "M" else (22, 24, 22)),
    "variants": {f"{s}_{k}": {"size": s, "look": k} for s in ("M", "L") for k in "ABC"},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["look"]
    role = {"A": PINK, "B": MINT, "C": JELLY}[k]
    top = H - 6                                    # room above for the cream and the cherry
    g.chamfer_box(0, 0, 0, W, 2, D, CREAM, corner=1)
    t = top
    g.chamfer_box(1, 2, 1, W - 1, t - 3, D - 1, role, corner=2)
    g.chamfer_box(2, t - 3, 2, W - 2, t - 1, D - 2, role, corner=2)
    g.chamfer_box(3, t - 1, 3, W - 3, t, D - 3, role, corner=1)
    if k == "C":
        c = W // 2
        r = 3 if W < 18 else 5
        g.box(c - r + 1, 5, c - r + 1, c + r - 1, 5 + 2 * r - 2, c + r - 1, LEMON)     # fruit cube inside
    else:
        # ribs: a one-voxel groove every fourth column on the two visible-heavy faces
        step = 4
        for x in range(3, W - 3, step):
            g.box(x, 3, 1, x + 1, t - 3, 2, None)
        for z in range(3, D - 3, step):
            g.box(1, 3, z, 2, t - 3, z + 1, None)
        g.paint(g.exposed_top() & g.is_(role), lt(role))
        g.paint(g.is_(role) & (g.Y < 4), sh(role))
    # cream topping and a cherry
    cx, cz = W // 2, D // 2
    rr = 3 if W < 18 else 5
    y = dollop(g, cx, t, cz, rr, CREAM, tip=False)
    g.box(cx - 1, y, cz - 1, cx + 1, y + 2, cz + 1, "roof.shade")
    g.set(cx, y + 2, cz, GLOW if False else "roof.shade")
