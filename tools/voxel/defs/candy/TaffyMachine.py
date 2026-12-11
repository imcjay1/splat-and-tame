"""Taffy-pull machine, the Taffy Works set-piece, decluttered to three clear shapes: a cabinet with a round sight glass
and two dials, two towers, and one long striped taffy strand slung between them, with a tray and twisted log at the
front (-Z). About 22 x 18 studs, 24 tall. Variants A mint machine with pink taffy, B lilac machine with lemon taffy.
Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(body=MINT, tower=LILAC, taffy=[PINK, CREAM]),
        "B": dict(body=LILAC, tower=MINT, taffy=[LEMON, CREAM])}

META = {
    "name": "C_TaffyMachine",
    "category": "building",
    "tags": ["candy", "setpiece", "building", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (44, 50, 36),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    cx = W // 2
    body, tower, taffy = L["body"], L["tower"], L["taffy"]
    # plinth and cabinet
    g.chamfer_box(0, 0, 0, W, 3, D, CREAM, corner=2)
    g.paint(g.is_(CREAM) & (g.Y == 0), sh(CREAM))
    g.chamfer_box(3, 3, 6, W - 3, 18, D - 3, body, corner=2, top=1)
    g.paint(g.exposed_top() & g.is_(body), lt(body))
    # front panel: a cream plate, one round sight glass and two gold dials
    g.box(6, 5, 5, W - 6, 15, 6, CREAM)
    glass = ((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - 10.5) ** 2 <= 4.6 ** 2) & (g.Z == 5)
    g.fill(glass, "window")
    g.paint(glass & (g.X < cx - 1) & (g.Y > 10), lt("window"))
    for x in (9, W - 11):
        g.box(x, 8, 4, x + 2, 10, 5, "gold")
        g.set(x, 10, 4, "gold.light")
    # towers
    for tx in (4, W - 10):
        g.chamfer_box(tx, 19, 12, tx + 6, 42, 24, tower, corner=1)
        g.paint(g.exposed_top() & g.is_(tower), lt(tower))
        g.chamfer_box(tx - 1, 40, 11, tx + 7, 43, 25, CREAM, corner=1)
    # the taffy strand: a sagging parabola between the towers, striped along its length
    x0, x1 = 10, W - 10
    mid, half = (x0 + x1) / 2, (x1 - x0) / 2
    def ycurve(x):
        return 37 - 7 * (1 - ((x - mid) / half) ** 2)
    strand = np.zeros(g.shape, bool)
    for x in range(x0, x1):
        ya, yb = int(ycurve(x)), int(ycurve(x + 1))
        lo, hi = min(ya, yb), max(ya, yb)
        g.box(x, lo, 14, x + 1, hi + 6, 21, taffy[0])
        strand[x, lo:hi + 6, 14:21] = True
    along = g.X + np.where(g.X < mid, -g.Y, g.Y) * 0.6
    g.paint(strand & (((along + g.Z) // 3).astype(int) % 2 == 1), taffy[1])
    g.paint(g.exposed_top() & strand & g.is_(taffy[0]), lt(taffy[0]))
    # output tray at the front with a twisted log
    g.box(10, 3, 0, W - 10, 5, 6, "metal")
    g.box(12, 5, 1, W - 12, 9, 5, taffy[0])
    g.paint((g.Y <= 9) & (g.Y >= 5) & (g.Z < 6) & (g.X >= 12) & (g.X < W - 12) & (((g.X + g.Y) // 3) % 2 == 1), taffy[1])
    sprinkles(g, g.is_(CREAM) & (g.Y < 3), [PINK, MINT, LEMON, LILAC], chance=0.05)
