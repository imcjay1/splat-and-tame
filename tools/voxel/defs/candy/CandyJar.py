"""Sweet jar: a bin packed with sweets in an open gold frame, so the sweets show from every side (a Glass pane would
hide them in the preview and cost a transparent part). 6 studs wide, 9 tall. Variants A mixed, B pink and lilac
gobstoppers, C mint and lemon. Anchor = base centre."""
from _helpers_candy import *

MIX = {"A": [PINK, MINT, LEMON, LILAC, ORANGE], "B": [PINK, LILAC, lt(PINK), BLUE], "C": [MINT, LEMON, lt(MINT), CREAM]}

META = {
    "name": "C_CandyJar",
    "category": "prop",
    "tags": ["candy", "decor", "stall"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (12, 18, 12),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    sweets = MIX[ctx.params["variant"]]
    rng = ctx.rng
    # sweets in 2 x 2 x 2 blocks, domed up to a heap above the rim
    for x in range(1, W - 1, 2):
        for z in range(1, D - 1, 2):
            edge = (x in (1, W - 3)) and (z in (1, D - 3))
            top = 12 if not edge else 10
            if (x in (3, 5, 7)) and (z in (3, 5, 7)):
                top = 16
            elif (x in (1, W - 3)) or (z in (1, D - 3)):
                top = 12
            else:
                top = 14
            for y in range(2, top, 2):
                g.box(x, y, z, x + 2, y + 2, z + 2, sweets[int(rng.integers(0, len(sweets)))])
    g.paint(g.exposed_top() & g.solid, "x") if False else None
    # frame: base plate, four corner posts, and a rim ring
    g.chamfer_box(0, 0, 0, W, 2, D, "gold", corner=1)
    for cx_ in (0, W - 2):
        for cz_ in (0, D - 2):
            g.box(cx_, 2, cz_, cx_ + 2, 12, cz_ + 2, "gold")
    g.box(0, 11, 0, W, 13, 2, "gold")
    g.box(0, 11, D - 2, W, 13, D, "gold")
    g.box(0, 11, 0, 2, 13, D, "gold")
    g.box(W - 2, 11, 0, W, 13, D, "gold")
    g.paint(g.exposed_top() & g.is_("gold"), "gold.light")
    g.paint(g.is_("gold") & (g.Y == 1), "gold.shade")
