"""Sweet jar: a glass jar (a Glass part, so the sweets show through in game) packed with sweets, a gold lid with a knob
and a gold base ring. 6 studs wide, 9 tall. Variants A mixed, B pink and lilac gobstoppers, C mint and lemon.
Anchor = base centre."""
from _helpers_candy import *

MIX = {"A": [PINK, MINT, LEMON, LILAC, ORANGE], "B": [PINK, LILAC, lt(PINK), BLUE], "C": [MINT, LEMON, lt(MINT), CREAM]}
GLASS = "jelly_blue.light"   # pale Glass, the same on every area palette

META = {
    "name": "C_CandyJar",
    "category": "prop",
    "tags": ["candy", "decor", "stall", "glass"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (12, 18, 12),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    sweets = MIX[ctx.params["variant"]]
    rng = ctx.rng
    # glass body: a one-voxel shell, slightly narrower neck at the top
    g.chamfer_box(1, 2, 1, W - 1, 12, D - 1, GLASS, corner=1)
    g.chamfer_box(2, 12, 2, W - 2, 14, D - 2, GLASS, corner=1)
    # sweets fill the inside in 2 x 2 x 2 blocks, up to the neck
    for x in range(2, W - 2, 2):
        for z in range(2, D - 2, 2):
            for y in range(2, 14, 2):
                g.box(x, y, z, x + 2, y + 2, z + 2, sweets[int(rng.integers(0, len(sweets)))])
    # gold base ring, lid and knob
    g.chamfer_box(0, 0, 0, W, 2, D, "gold", corner=1)
    g.chamfer_box(1, 14, 1, W - 1, 16, D - 1, "gold", corner=1)
    g.box(W // 2 - 1, 16, D // 2 - 1, W // 2 + 1, 18, D // 2 + 1, "gold.light")
    g.paint(g.exposed_top() & g.is_("gold"), "gold.light")
    g.paint(g.is_("gold") & (g.Y == 1), "gold.shade")
    g.paint(g.is_("gold") & (g.Y == 14), "gold.shade")
