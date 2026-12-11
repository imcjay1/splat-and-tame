"""Wooden fence, 16 studs per segment along X. Variant Run = one post at its left end plus two rails that reach the
segment's right edge, so runs chain end to end; variant Post = the closing post for the end of a run.
Anchor = bottom centre of the footprint (Run 32 x 3 voxels, Post 3 x 3); rotate 90 degrees for runs along Z.
Chaining: Run anchors sit 16 studs apart; the closing Post sits 0.75 studs past the last Run's right edge
(its centre is half a post from the edge)."""
import numpy as np
from voxkit import noise

META = {
    "name": "FenceSegment",
    "category": "fence",
    "tags": ["fence", "boundary"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (tile if p.get("variant") == "Run" else 3, 10, 3),
    "variants": {"Run": {}, "Post": {}},
}


def post(g, x0):
    g.box(x0, 0, 0, x0 + 3, 9, 3, "wood")
    g.box(x0 + 1, 9, 1, x0 + 2, 10, 2, "wood")  # stepped cap
    m = (g.X >= x0) & (g.X < x0 + 3) & (g.Y < 9)
    g.planks(m, ("wood", "wood.light", "wood.shade"), width=1, axis="x")
    g.paint(m & (g.Y == 8), "wood.light")
    g.paint(m & (g.Y == 0), "wood.shade")


def build(g, ctx):
    post(g, 0)
    if ctx.params["variant"] == "Post":
        return
    W = g.W
    for y0 in (3, 6):
        g.box(3, y0, 1, W, y0 + 2, 2, "wood")
        rail = (g.X >= 3) & (g.Y >= y0) & (g.Y < y0 + 2) & (g.Z == 1)
        boards = (g.X - 3) // 8
        r = noise.hash3(boards, np.full_like(boards, y0), np.zeros_like(boards), ctx.seed)
        g.paint(rail & (r < 0.4), "wood.light")
        g.paint(rail & (g.Y == y0), "wood.shade")
        g.paint(rail & ((g.X - 3) % 8 == 4) & (g.Y == y0 + 1), "metal")  # nail heads mid-board
