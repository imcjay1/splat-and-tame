"""Pastel waterfall: a stream tile that drops off a candy ledge. 16 x 16 studs; the stream arrives at the back (+Z) on the
top ledge (walkable top at 6 studs), pours over a rounded lip as one Glass sheet and lands in a froth-ringed pool at ground
level in front (-Z). Water colour comes from the palette. Variants A and B differ in the sheet width and froth."""
from _helpers_candy import *

META = {
    "name": "C_Waterfall",
    "category": "building",
    "tags": ["candy", "water", "setpiece"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (32, 24, 32), "ground_y": 12, "closed": ["-x", "+x", "+z"],
    "budget": 2400,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    cx = W // 2
    A = ctx.params["variant"] == "A"
    LEDGE = 12
    X, Z = g.X + 0.5, g.Z + 0.5
    # ledge block (back half) with a sponge face and an icing top; the front is the pool basin
    g.box(0, 0, 16, W, LEDGE - 2, D, "soil")
    g.box(0, LEDGE - 2, 16, W, LEDGE, D, "grass")
    g.paint(g.solid & (g.Y % 4 == 2) & (g.Y < LEDGE - 2), "soil.shade")
    g.paint(g.solid & (g.Y < 2), "soil.shade")
    g.box(0, 0, 0, W, 2, 16, "soil")
    g.box(0, 2, 0, 3, 6, 16, "soil"); g.box(W - 3, 2, 0, W, 6, 16, "soil")         # pool rim walls
    g.paint(g.is_("soil") & (g.X < 3) & (g.Y >= 5), "grass")
    g.paint(g.is_("soil") & (g.X >= W - 3) & (g.Y >= 5), "grass")
    # channel on top of the ledge leading to the lip, with banks
    half = 6 if A else 5
    chan = (np.abs(X - cx) <= half) & (g.Z >= 16) & (g.Y >= LEDGE - 2) & (g.Y < LEDGE)
    g.fill(chan, None)
    g.fill((np.abs(X - cx) <= half) & (g.Z >= 16) & (g.Y == LEDGE - 3), CREAM)
    g.fill((np.abs(X - cx) <= half) & (g.Z >= 16) & (g.Y >= LEDGE - 2) & (g.Y < LEDGE - 1), "water")
    # the sheet: pours from the lip (z=16) to the pool, slightly widening as it falls
    wob = noise.value2d(H, 1, 4.0, g.seed + 3)[:, 0]
    for y in range(3, LEDGE - 1):
        w = half + (LEDGE - y) // 5 + int(round(wob[y]))
        g.box(cx - w, y, 13, cx + w, y + 1, 16, "water")
    g.box(cx - half, LEDGE - 3, 13, cx + half, LEDGE - 1, 17, "water")                # the rounded lip
    # pool and froth
    g.fill((g.Z < 16) & (g.Y >= 2) & (g.Y < 4) & (np.abs(X - cx) < 13), "water")
    for (x, z, r) in ((cx - 7, 10, 2.5), (cx - 2, 12, 3.0), (cx + 4, 11, 2.5), (cx + 8, 8, 2.0), (cx - 10, 5, 2.0), (cx + 1, 7, 2.2)):
        ball(g, x, 4, z, r, CREAM)
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
    g.paint(g.exposed_top() & g.is_("grass"), "grass.light")
