"""P_IndexBoard_A: creature index board, 10 x 6 studs footprint, 18 studs tall. A stout stone plinth (the 6 x 6 x 3 base),
two posts, a big board with a leather-bound book crest and a blank plate for a SurfaceGui. The plate faces the FRONT (-Z),
flush with the bounding face (BuildWorld's old 180 degree special case for this prop must go). Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_IndexBoard",
    "category": "prop",
    "tags": ["board", "plot", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (20, 36, 12),
    "budget": 1000,
    "variants": {"A": {}},
    "sockets": {"plateFront": {"face": "Front", "sizeStuds": [8, 5], "centreStuds": [0, 8.5, -3],
                               "note": "flush with the front bounding face; SurfaceGui Face = Front"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.chamfer_box(2, 0, 0, 18, 2, D, "stone", corner=2)
    g.chamfer_box(3, 2, 1, 17, 6, D - 1, "stone", corner=1)
    ashlar(g, g.is_("stone"), course=2, lens=(4, 5, 3), seed=7, joint_chance=0.5)
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    for px in (3, 14):
        g.box(px, 6, 3, px + 3, 26, 9, "wood")
        g.box(px - 1, 24, 2, px + 4, 25, 10, "wood.light")
    boards_x(g, g.is_("wood") & (g.Y > 6), width=1, seed=9, grain=0.0)
    g.box(0, 10, 0, W, 26, 3, "bark")                                      # board
    g.box(2, 12, 0, W - 2, 24, 1, "trim")                                  # plate, flush with the front face
    g.paint(region(g, 0, 10, 1, W, 26, 3) & ~region(g, 2, 12, 1, W - 2, 24, 3), "bark")
    for (x, y) in ((1, 11), (W - 2, 11), (1, 25), (W - 2, 25)):
        g.set(x, y, 0, "gold")
    # leather-bound book crest above the board
    book = ["..#####..", ".#######.", "####.####", "####.####", "####.####", ".#######.", "..#####.."]
    for j, row in enumerate(book):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(5 + i, 27 + 6 - j, 4, 6 + i, 28 + 6 - j, 8, "roof" if i != 4 else "gold")
    g.paint(region(g, 5, 27, 4, 14, 34, 5), "roof.shade")
    # hood and lanterns
    g.box(0, 26, 0, W, 27, 6, "roof")
    shingles(g, g.is_("roof") & (g.Y == 26), 26, tile=3, rows=1, seed=4)
    lantern(g, 1, 28, 2, size=2)
    lantern(g, W - 3, 28, 2, size=2)
