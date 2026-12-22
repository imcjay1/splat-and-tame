"""M_StoreB: the small store podium, 8 x 8 studs with a 2 stud stage, for a row of three. The stage turns in slow quarter
clicks and three paint drops climb round the item. Front faces -Z. Parts: Body, Turn, Drop (three)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_StoreB", (16, 8, 16), ["Body", "Turn", "Drop"], budget=900)
MACHINE = {
    "kind": "StoreB", "radius": 90, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Turn", "j": (8, 3, 8)}] + [{"n": "Drop", "i": i, "j": (8, 4, 8)} for i in (1, 2, 3)],
    "mount": (8, 5, 8), "mountParent": "Turn",
    "spots": {"item": (8, 12, 8)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 8, 8, 7.8, 0, 1, "gold")
        octagon(g, 8, 8, 7.0, 1, 3, "accent2")
        octagon(g, 8, 8, 7.0, 2, 3, "accent2.light")
        g.fill(disc(g, "y", 8, 8, 5.8, 2, 4), "gold")
        for x, h in ((4, 1), (7, 2), (10, 1)):
            g.box(x, 3 - h, 0, x + 2, 3, 1, "trim")
        g.box(4, 2, 0, 12, 3, 2, "trim")
    elif v == "Turn":
        g.fill(disc(g, "y", 8, 8, 5.0, 3, 5), "trim")
        splat(g, "y", 8, 8, 3.6, 4, 5, "accent2", seed=0.3)
    else:
        g.box(7, 4, 7, 9, 6, 9, "accent")
        g.box(7, 6, 7, 8, 7, 8, "accent.light")
