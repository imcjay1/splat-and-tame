"""Licorice fence: twisted licorice rails between licorice posts capped with gumballs. Chaining: Run = one post at its left end
plus two rails reaching the segment's right edge (16 studs per run), so Run anchors sit 16 studs apart; Post = the
closing post, placed where the next Run's post would go. Rotate 90 degrees for runs along Z. Variants A pink gumballs, B mint, C lemon.
Anchor = bottom centre of the footprint."""
from _helpers_candy import *

CAP = {"A": PINK, "B": MINT, "C": LEMON}
PW = 6   # post width in voxels (3 studs): the gumball cap is the full width, the licorice shaft is 4 wide

META = {
    "name": "C_LicoriceFence",
    "category": "fence",
    "tags": ["candy", "fence", "boundary"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: (tile if p["kind"] == "Run" else PW, 20, PW),
    "variants": {f"{k}_{c}": {"kind": k, "cap": c} for k in ("Run", "Post") for c in "ABC"},
}


def post(g, cap):
    g.box(1, 0, 1, 5, 13, 5, LIC)
    g.paint((g.X < PW) & (g.Y < 13) & (((g.Y + g.X + g.Z) // 2) % 2 == 0), lt(LIC))
    g.chamfer_box(0, 12, 0, PW, 20, PW, cap, corner=2, top=1)           # gumball
    g.paint(g.exposed_top() & g.is_(cap), lt(cap))
    g.paint(g.is_(cap) & (g.X == 1) & (g.Z == 0) & (g.Y >= 16) & (g.Y < 19), lt(cap))


def build(g, ctx):
    cap = CAP[ctx.params["cap"]]
    post(g, cap)
    if ctx.params["kind"] == "Post":
        return
    # two twisted rails from the post to the right edge of the segment
    for y0 in (3, 8):
        g.box(5, y0, 2, g.W, y0 + 3, 4, LIC)
        g.paint((g.X >= 5) & (g.Y >= y0) & (g.Y < y0 + 3) & (((g.X + g.Y) // 2) % 2 == 0), lt(LIC))
