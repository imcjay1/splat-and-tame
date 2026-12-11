"""Giant jelly-bean pile, a Sugar Shelf hero: ten glossy jelly beans heaped in rings with one standing on top, each
lying along the ring so the pile reads as tumbled. 32 studs wide, 24 tall. Variants A to C change the colour order.
Anchor = base centre."""
from _helpers_candy import *

ORDER = {"A": [PINK, LEMON, LILAC, ORANGE, BLUE, MINT], "B": [MINT, PINK, ORANGE, LILAC, LEMON, BLUE],
         "C": [ORANGE, BLUE, PINK, MINT, LEMON, LILAC]}
RX, RY = 10.0, 6.6

META = {
    "name": "C_JellyBeanPile",
    "category": "building",
    "tags": ["candy", "setpiece", "tall", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (64, 52, 64),
    "budget": 6000,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def bean(g, x, y, z, role, axis):
    rx, ry, rz = {"x": (RX, RY, RY * 0.95), "z": (RY * 0.95, RY, RX), "y": (RY, RX, RY * 0.95)}[axis]
    yy = (g.Y // 2) * 2 + 1.0
    m = (((g.X + 0.5 - x) / rx) ** 2 + ((yy - y) / ry) ** 2 + ((g.Z + 0.5 - z) / rz) ** 2) <= 1.0
    g.fill(m, role)
    own = m & g.is_(role)
    g.paint(own & g.exposed_top(), lt(role))
    g.paint(own & (g.Y < y - ry * 0.6), sh(role))
    return own


def build(g, ctx):
    W, H, D = g.shape
    cx = cz = W // 2
    cols = ORDER[ctx.params["variant"]]
    k = 0
    for (n, rad, y, rot) in ((5, 17.5, RY, 0.3), (3, 9.0, RY + 9.5, 0.9), (1, 0.0, RY + 19, 0.4)):
        for i in range(n):
            a = 2 * np.pi * i / n + rot
            x, z = cx + rad * np.cos(a), cz + rad * np.sin(a)
            tang = abs(np.sin(a)) > 0.7071               # long axis along the ring tangent
            bean(g, x, y, z, cols[k % 6], "x" if tang else "z")
            k += 1
    bean(g, cx, RY + 19 + 0.3 * RY + RX - 3, cz, cols[k % 6], "y")
