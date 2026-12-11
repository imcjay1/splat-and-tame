"""Taffy-pull machine, the Taffy Works set-piece: a cabinet with a sight glass, dials and lamps, two towers with
pull pegs, a long sagging strand of striped taffy slung between them, a hopper, a steam pipe with a puff and a tray
with a twisted taffy log at the front (-Z). About 22 x 18 studs, 28 tall. Variants A mint machine with pink taffy,
B lilac machine with lemon taffy. Anchor = base centre."""
from _helpers_candy import *

LOOK = {"A": dict(body=MINT, tower=LILAC, taffy=[PINK, CREAM], hop=LEMON),
        "B": dict(body=LILAC, tower=MINT, taffy=[LEMON, CREAM], hop=PINK)}

META = {
    "name": "C_TaffyMachine",
    "category": "building",
    "tags": ["candy", "setpiece", "building", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (44, 58, 36),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    L = LOOK[ctx.params["variant"]]
    cx = W // 2
    body, tower, taffy, hop = L["body"], L["tower"], L["taffy"], L["hop"]
    # plinth and cabinet
    g.chamfer_box(0, 0, 0, W, 3, D, CREAM, corner=2)
    g.paint(g.is_(CREAM) & (g.Y == 0), sh(CREAM))
    g.chamfer_box(3, 3, 6, W - 3, 18, D - 3, body, corner=2, top=1)
    g.box(2, 17, 5, W - 2, 18, 7, CREAM)                           # front trim along the top edge
    g.paint(g.exposed_top() & g.is_(body), lt(body))
    # front panel: a cream plate with a round sight glass, three gold dials and two lamps (Neon)
    g.box(6, 5, 5, W - 6, 15, 6, CREAM)
    glass = ((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - 10.5) ** 2 <= 4.6 ** 2) & (g.Z == 5)
    g.fill(glass, "window")
    g.paint(glass & (g.X < cx - 1) & (g.Y > 10), lt("window"))
    for i, x in enumerate((9, W - 12, W - 9)):
        g.box(x, 8, 4, x + 2, 10, 5, "gold")
        g.set(x, 10, 4, "gold.light")
    g.set(9, 12, 4, GLOW)
    g.set(10, 12, 4, GLOW)
    g.box(W - 12, 12, 4, W - 8, 13, 5, "metal")
    # towers with pegs and a cog on each front face
    for tx in (4, W - 10):
        g.chamfer_box(tx, 19, 12, tx + 6, 46, 24, tower, corner=1)
        g.paint(g.exposed_top() & g.is_(tower), lt(tower))
        g.box(tx - 1, 44, 11, tx + 7, 47, 25, CREAM)
        cogx = tx + 3
        cog = ((g.X + 0.5 - cogx) ** 2 + (g.Y + 0.5 - 30) ** 2 <= 3.2 ** 2) & (g.Z == 11)
        g.fill(cog, "gold")
        g.fill(((g.X + 0.5 - cogx) ** 2 + (g.Y + 0.5 - 30) ** 2 <= 1.0) & (g.Z == 11), "gold.shade")
        g.box(tx + 2, 33, 11, tx + 4, 34, 12, "gold")
    # pegs (metal) at the top inner side of each tower
    g.box(10, 38, 14, 15, 44, 21, "metal")
    g.box(W - 15, 38, 14, W - 10, 44, 21, "metal")
    # the taffy strand: a sagging parabola between the pegs, 5 thick, stripes twisting along its length
    x0, x1 = 12, W - 12
    mid, half = (x0 + x1) / 2, (x1 - x0) / 2
    def ycurve(x):
        return 40 - 9 * (1 - ((x - mid) / half) ** 2)
    strand = np.zeros(g.shape, bool)
    for x in range(x0 - 2, x1 + 2):
        ya, yb = int(ycurve(x)), int(ycurve(x + 1))
        lo, hi = min(ya, yb), max(ya, yb)
        g.box(x, lo, 14, x + 1, hi + 6, 21, taffy[0])
        strand[x, lo:hi + 6, 14:21] = True
    along = g.X + np.where(g.X < mid, -g.Y, g.Y) * 0.6
    g.paint(strand & (((along + g.Z) // 3).astype(int) % 2 == 1), taffy[1])
    g.paint(g.exposed_top() & strand & g.is_(taffy[0]), lt(taffy[0]))
    # hopper behind: an inverted frustum with a rim, dripping a blob of taffy down the back
    g.stepped_frustum(cx, 28, 3, 7, 19, 31, hop)
    ring(g, cx, 28, 8, 5.5, 31, 33, CREAM)
    disc(g, cx, 28, 5, 31, 32, taffy[0])
    g.paint(g.exposed_top() & g.is_(hop), lt(hop))
    # steam pipe at the back right, with a puff of cotton cloud
    px = W - 8
    g.cylinder(px, 30, 2, 19, 40, "metal")
    g.paint(g.is_("metal") & (g.Y > 36), "metal.light")
    ball(g, px, 43, 30, 3.5, CREAM)
    ball(g, px - 2, 47, 30, 3.0, CREAM)
    ball(g, px + 1, 51, 31, 2.6, lt(CREAM))
    # output tray at the front with a twisted log
    g.box(10, 3, 0, W - 10, 5, 6, "metal")
    g.box(12, 5, 1, W - 12, 9, 5, taffy[0])
    g.paint((g.Y <= 9) & (g.Y >= 5) & (g.Z < 6) & (g.X >= 12) & (g.X < W - 12) & (((g.X + g.Y) // 3) % 2 == 1), taffy[1])
    g.chamfer_box(10, 5, 1, 12, 9, 5, taffy[1], corner=1)
    g.chamfer_box(W - 12, 5, 1, W - 10, 9, 5, taffy[1], corner=1)
    sprinkles(g, g.is_(CREAM) & (g.Y < 3), [PINK, MINT, LEMON, LILAC], chance=0.05)
