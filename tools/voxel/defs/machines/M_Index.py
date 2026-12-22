"""M_Index: the pet Index, 10 x 20 x 6 studs: a big picture book that turns its own pages. The blank plate for the word
stays where the old board had it (8 x 5 studs, centre 8.5 up, facing -Z); the open book over it faces the path (+Z), with
its spine and a gold paw on the other side. Parts: Body, Page (two), Ribbon."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Index", (20, 40, 12), ["Body", "Page", "Ribbon"], budget=1500)
META["sockets"] = {"plateFront": {"face": "Front", "sizeStuds": [8, 5], "centreStuds": [0, 8.5, -3], "note": "as P_IndexBoard"}}
MACHINE = {
    "kind": "Index", "radius": 85, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Page", "i": 1, "j": (10, 26, 9)}, {"n": "Page", "i": 2, "j": (10, 26, 9)}, {"n": "Ribbon", "j": (10, 26, 9)}],
    "spots": {"book": (10, 33, 10)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(1, 0, 0, 19, 2, 12, "stone", corner=2)
        g.chamfer_box(3, 2, 1, 17, 6, 11, "stone.light", corner=1)
        g.box(4, 6, 3, 16, 12, 9, "roof.shade")                           # a stack of books is the lectern
        g.box(3, 6, 2, 17, 8, 10, "berry")
        g.box(4, 6, 1, 16, 8, 2, None)
        g.box(4, 8, 2, 16, 10, 10, "jelly_lime.shade")
        g.box(3, 10, 3, 17, 12, 10, "roof")
        for y, r in ((7, "trim"), (9, "trim"), (11, "trim")):
            g.paint(R(g, 0, y - 1, 9, 20, y, 12) & g.solid, r)
        g.box(0, 10, 0, 20, 26, 3, "bark")                                # the plate, exactly where it was
        g.box(2, 12, 0, 18, 24, 1, "trim")
        for x, y in ((0, 10), (19, 10), (0, 25), (19, 25)):
            g.box(x, y, 0, x + 1, y + 1, 3, "gold")
        # path side of the board: a cover with a paw
        g.box(1, 12, 3, 19, 25, 5, "roof")
        g.box(1, 12, 3, 19, 13, 5, "gold")
        bitmap(g, PAW, 7, 15, 5, 6, {"#": "gold"})
        # the open book
        g.box(0, 26, 5, 20, 38, 7, "roof")                                # covers
        g.box(9, 25, 4, 11, 39, 7, "gold")                                # spine
        bitmap(g, PAW, 2, 29, 4, 5, {"#": "gold"})
        bitmap(g, PAW, 12, 29, 4, 5, {"#": "gold"})
        for x0, x1 in ((1, 10), (10, 19)):
            g.box(x0, 27, 7, x1, 37, 8, "trim")
            g.box(x0 if x0 > 5 else x0, 27, 7, x0 + 1 if x0 < 5 else x0, 37, 8, "trim.shade")
        for x0, role in ((2, "accent"), (12, "accent2")):                 # painted animals on the open spread
            bitmap(g, PAW, x0, 30, 8, 9, {"#": role})
            g.box(x0, 28, 8, x0 + 6, 29, 9, "stone.shade")
        lit(g, "roof", "stone", foot=False)
    elif v == "Page":                                                     # hinged on the spine, drawn lying on the right
        g.box(10, 27, 9, 19, 37, 10, "trim")
        g.box(18, 27, 9, 19, 37, 10, "trim.shade")
        bitmap(g, PAW, 12, 30, 10, 11, {"#": "orange"})
        g.box(12, 28, 10, 18, 29, 11, "stone.shade")
        bitmap(g, PAW, 12, 30, 8, 9, {"#": "jelly_lime"})
    else:
        g.box(9, 22, 9, 11, 27, 10, "berry")
        g.box(9, 20, 9, 10, 22, 10, "berry")
        g.box(10, 21, 9, 11, 22, 10, "berry")
