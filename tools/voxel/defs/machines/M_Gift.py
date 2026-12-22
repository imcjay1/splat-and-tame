"""M_Gift: the Daily Gift, 6 x 10 x 6 studs: a present with a face. Asleep until a gift is ready; then something inside
keeps shoving the lid up. Front faces -Z. Parts: Body, Eyelids (shrink away when it wakes), Lid (hinged at the back), Bow,
Prize (the star that is trying to get out)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Gift", (12, 22, 12), ["Body", "Eyelids", "Lid", "Bow", "Prize"], budget=1100)
MACHINE = {
    "kind": "Gift", "radius": 80, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Prize", "j": (6, 8, 6)}, {"n": "Eyelids", "j": (6, 10, 1)}, {"n": "Lid", "j": (6, 12, 11.5)},
              {"n": "Bow", "j": (6, 15, 6), "p": "Lid"}],
    "spots": {"mouth": (6, 13, 4)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.chamfer_box(0, 0, 0, 12, 2, 12, "stone", corner=2)
        g.chamfer_box(1, 2, 1, 11, 12, 11, "trim", corner=0)
        g.box(1, 2, 1, 11, 3, 11, "gold")
        for a, b in ((5, 7),):                                            # ribbon down all four sides
            g.box(a, 3, 0, b, 12, 12, "accent")
            g.box(0, 3, a, 12, 12, b, "accent")
        g.box(5, 3, 0, 7, 12, 1, None)                                    # none over the face
        g.box(5, 3, 1, 7, 12, 2, "trim")
        g.box(2, 4, 1, 4, 5, 2, "accent.light")                           # cheeks
        g.box(8, 4, 1, 10, 5, 2, "accent.light")
        for x in (3, 7):                                                  # eyes
            g.box(x, 6, 0, x + 2, 9, 1, "ink")
            g.box(x, 8, 0, x + 1, 9, 1, "snow")
        g.box(5, 5, 0, 7, 6, 1, "accent.shade")                           # a small smile
        g.box(2, 11, 2, 10, 12, 10, "glow")                               # light inside, under the lid
        g.box(4, 11, 4, 8, 12, 8, "scorch")
    elif v == "Eyelids":
        for x in (3, 7):
            g.box(x, 6, 0, x + 2, 9, 1, "trim")
            g.box(x, 6, 0, x + 2, 7, 1, "ink.light")
    elif v == "Lid":
        g.chamfer_box(0, 12, 0, 12, 15, 12, "accent", corner=0)
        g.box(0, 12, 0, 12, 13, 12, "accent.shade")
        g.box(5, 12, 0, 7, 15, 12, "gold")
        g.box(0, 12, 5, 12, 15, 7, "gold")
        g.box(1, 14, 1, 11, 15, 11, "accent.light")
        g.box(5, 14, 0, 7, 15, 12, "gold")
        g.box(0, 14, 5, 12, 15, 7, "gold")
    elif v == "Bow":
        for x0, x1 in ((1, 5), (7, 11)):
            g.box(x0, 16, 4, x1, 19, 8, "gold")
            g.box(x0 + 1, 17, 3, x1 - 1, 18, 9, "gold.dark")
            g.box(x0, 18, 4, x1, 19, 8, "gold.light")
        g.box(5, 15, 4, 7, 18, 8, "gold.dark")
        g.box(3, 15, 2, 5, 16, 5, "gold")
        g.box(7, 15, 2, 9, 16, 5, "gold")
    else:
        bitmap(g, STAR7, 2, 4, 5, 7, {"#": "gold"})
        g.box(5, 6, 4, 6, 8, 5, "glow")
