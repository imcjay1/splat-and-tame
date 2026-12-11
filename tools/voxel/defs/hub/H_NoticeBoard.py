"""H_NoticeBoard_A / B: notice board (A) and quest board (B) for the hub. A: a wide plank board on two posts under a
shingled hood, a blank plate (7 x 4 studs, flush with the front -Z face, SurfaceGui for
live notices). B: taller quest board with a gold exclamation crest, a lantern each side, a stone footing and a blank plate
for quest text. 10 x 3 x 10 studs / 10 x 3 x 13 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_NoticeBoard",
    "category": "prop",
    "tags": ["board", "hub", "solid"],
    "island": "hub",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (20, 20, 6) if p["variant"] == "A" else (22, 28, 6),
    "budget": 1000,
    "variants": {"A": {}, "B": {}},
    "sockets": {"plateFront": {"face": "Front", "sizeStuds": [7, 4], "centreStuds": [0, 6, -1.5],
                               "note": "blank plate flush with the front bounding face; SurfaceGui Face = Front"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    g.chamfer_box(0, 0, 0, W, 3, D, "stone", corner=1)
    ashlar(g, g.is_("stone"), course=2, lens=(5, 4), seed=9, joint_chance=0.5)
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    top = 16 if not B else 21
    for px in (2, W - 5):
        g.box(px, 3, 2, px + 3, top, 5, "wood")
    boards_x(g, g.is_("wood") & (g.Y > 3), width=1, seed=5, grain=0.0)
    y0, y1 = 6, 16 if not B else 18
    g.box(0, y0, 0, W, y1, 2, "bark")
    g.box(2, y0 + 2, 0, W - 2, y1 - 2, 1, "trim")                         # blank plate, flush z = 0
    g.paint(region(g, 0, y0, 1, W, y1, 2), "bark.shade")
    for (x, y) in ((1, y0 + 1), (W - 2, y0 + 1), (1, y1 - 2), (W - 2, y1 - 2)):
        g.set(x, y, 0, "gold")
    g.box(0, top, 0, W, top + 1, 5, "roof")
    shingles(g, g.is_("roof") & (g.Y == top), top, tile=3, rows=1, seed=3)
    if not B:
        # painted pinned notes at the sides of the plate, in the spare margin
        for (x, y, c) in ((3, y1 - 2, "flower_a"), (W - 4, y0 + 2, "flower_b")):
            pass
        g.paint(region(g, 0, y0, 0, 2, y1, 1), "bark.light")
    else:
        # exclamation crest above the hood
        g.box(W // 2 - 1, top + 1, 1, W // 2 + 1, top + 5, 3, "gold")
        g.box(W // 2 - 1, top + 6, 1, W // 2 + 1, top + 7, 3, "gold") if False else None
        g.box(W // 2 - 1, top + 6, 1, W // 2 + 1, top + 8, 3, "gold")
        g.paint(region(g, W // 2 - 1, top + 1, 1, W // 2, top + 8, 3), "gold.shade") if False else None
        lantern(g, 0, top + 1, 1, size=2)
        lantern(g, W - 2, top + 1, 1, size=2)
        g.box(0, 3, 0, 2, y0, 2, "bark") if False else None
