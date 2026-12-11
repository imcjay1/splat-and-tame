"""H_Leaderboard_A: 'Highest stage' leaderboard board, 12 x 2 x 10 studs. A broad plank board on two stout posts under a
shingled hood, a gold trophy crest and a lantern each side. The blank face (10 x 6 studs, flush with the -Z bounding
face) is for a SurfaceGui. Front faces -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Leaderboard",
    "category": "prop",
    "tags": ["leaderboard", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (28, 28, 6),
    "budget": 800,
    "variants": {"A": {}},
    "sockets": {"plateFront": {"face": "Front", "sizeStuds": [11, 6.5], "centreStuds": [0, 4.75, -1.5],
                               "note": "flush with the front bounding face; SurfaceGui Face = Front"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    for px in (1, W - 5):
        g.chamfer_box(px - 1, 0, 0, px + 5, 2, D, "stone", corner=1)
        g.box(px, 2, 2, px + 4, 22, 5, "wood")
        g.box(px - 1, 20, 1, px + 5, 21, 6, "wood.light")
    boards_x(g, g.is_("wood") & (g.Y > 2), width=1, seed=5, grain=0.0)
    # board: 2 voxels thick; frame at the edge, blank cream face flush at z = 0
    g.box(0, 6, 0, W, 20, 2, "bark")
    g.box(2, 8, 0, W - 2, 18, 1, "trim")
    g.paint(region(g, 2, 8, 1, W - 2, 18, 2), "bark.shade")
    g.paint(region(g, 0, 6, 1, W, 20, 2) & ~region(g, 2, 8, 1, W - 2, 18, 2), "bark")
    # a gold stud on each corner of the frame
    for (x, y) in ((1, 7), (W - 2, 7), (1, 19), (W - 2, 19)):
        g.set(x, y, 0, "gold")
    # hood
    g.box(0, 20, 0, W, 21, 5, "roof")
    g.box(1, 21, 1, W - 1, 22, 4, "roof")
    g.box(2, 22, 2, W - 2, 23, 3, "roof")
    shingles(g, g.is_("roof"), 20, tile=3, rows=1, seed=3)
    # trophy crest on the hood
    cup = ["#...#", "#####", ".###.", "..#..", ".###."]
    for j, row in enumerate(cup):
        for i, ch in enumerate(row):
            if ch == "#":
                g.box(W // 2 - 2 + i, 23 + 4 - j, 2, W // 2 - 1 + i, 24 + 4 - j, 4, "gold")
    # lanterns on top of the posts' hood corners
    lantern(g, 2, 23, 1, size=2)
    lantern(g, W - 4, 23, 1, size=2)
