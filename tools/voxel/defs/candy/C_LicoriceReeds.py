"""Licorice reeds: a clump of tall twisted licorice sticks with sugared tips, the deep wine contrast of the Licorice
Thicket. About 6 x 6 studs, up to 17 studs tall. Variants A pink tips, B mint tips, C lemon tips and a taller
sparse clump. Anchor = clump centre."""
from _helpers_candy import *

REEDS = [(6, 6, 30), (10, 8, 22), (4, 10, 16), (9, 3, 26), (13, 11, 14), (2, 4, 12), (11, 14, 19), (7, 12, 29)]
STICK = "berry.dark"     # deep wine-red licorice (the black "ink" read as spikes against the lawn)
TIP = {"A": PINK, "B": MINT, "C": LEMON}

META = {
    "name": "C_LicoriceReeds",
    "category": "foliage",
    "tags": ["candy", "bush", "decor", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (16, 36, 16),
    "variants": {"A": {}, "B": {}, "C": {"tall": 1}},
}


def build(g, ctx):
    tip = TIP[ctx.params["variant"]]
    reeds = REEDS if not ctx.params.get("tall") else [(x, z, int(h * 1.15)) for x, z, h in REEDS[:6]]
    for x, z, h in reeds:
        g.box(x, 0, z, x + 2, h, z + 2, STICK)
        # twist: light diagonal bands that wrap round the stick
        for y in range(1, h):
            if (y // 2) % 2 == 0:
                g.set(x + (y // 2) % 2, y, z, lt(STICK))
                g.set(x + 1, y, z + 1, lt(STICK))
        g.box(x, h, z, x + 2, h + 2, z + 2, tip)        # sugared tip
        g.box(x, h + 2, z, x + 2, h + 3, z + 2, lt(tip))
    # sugar crust at the foot
    base = np.zeros(g.shape, bool)
    for x, z, h in reeds:
        base |= (abs(g.X - x - 0.5) < 3) & (abs(g.Z - z - 0.5) < 3) & (g.Y == 0)
    g.fill(base & ~g.solid, CREAM)
    g.speckle(g.is_(CREAM), lt(CREAM), 0.1)
