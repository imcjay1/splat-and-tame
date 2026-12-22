"""M_BlasterRange: the Range stand: a brass and blue telescope that keeps stretching until it finds what it is looking for,
wound out by a crank wheel under the board. Parts: Body, Crank, Tube (nods), Tube1 and Tube2 (slide out of it)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_BlasterRange", STAND, ["Body", "Crank", "Tube", "Tube1", "Tube2"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "BlasterRange", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Crank", "j": (10, 5.5, 11)}, {"n": "Tube", "j": (6, 25, 6)},
              {"n": "Tube1", "j": (6, 25, 6), "p": "Tube"}, {"n": "Tube2", "j": (6, 25, 6), "p": "Tube1"}],
    "spots": {"lens": (15, 25, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        stand_foot(g)
        g.chamfer_box(3, 2, 1, 17, 9, 11, "jelly_blue", corner=2)
        g.box(5, 2, 9, 15, 9, 10, "ink.light")                            # dark dial behind the crank
        g.box(4, 2, 10, 5, 9, 11, "gold")
        g.box(15, 2, 10, 16, 9, 11, "gold")
        stand_board(g, "jelly_blue")
        # two brass columns carry the deck: slimmer shoulders than the other stands
        for x in (0, 18):
            g.box(x, 2, 6, x + 2, 19, 9, "gold")
            for y in (2, 10, 18):
                g.box(x, y, 5, x + 2, y + 1, 10, "gold.dark")
        g.fill(disc(g, "y", 10, 6, 5.9, 19, 20) | R(g, 3, 19, 2, 17, 20, 11), "ink.light")
        g.fill(disc(g, "y", 6, 6, 4.2, 20, 21), "gold")
        # the fork the tube nods in
        for z in (1, 10):
            g.box(4, 21, z, 8, 26, z + 1, "jelly_blue.shade")
            g.box(5, 24, z, 7, 26, z + 1, "gold")
        # a little star chart on the deck
        for x, y in ((12, 20), (14, 20), (15, 20)):
            g.box(x, y, 8, x + 1, y + 1, 9, "trim")
        lit(g, "jelly_blue", foot=False)
    elif v == "Crank":
        g.fill(gear(g, "z", 10, 5.5, 3.4, 8, 10, 12, inner=1.3), "gold")
        g.box(9, 4, 10, 11, 7, 12, "gold.dark")
        g.box(12, 5, 11, 13, 6, 12, "jelly")                              # the handle: the turn reads from it
    elif v == "Tube":                                                   # solid: the inner tubes simply slide through it
        g.fill(disc(g, "x", 25, 6, 3.3, 1, 11), "jelly_blue")
        for x in (2, 6, 10):
            g.fill(disc(g, "x", 25, 6, 3.7, x, x + 1), "gold")
        g.fill(disc(g, "x", 25, 6, 3.7, 11, 12), "gold.dark")
        g.fill(disc(g, "x", 25, 6, 2.3, 0, 1), "metal")                   # eyepiece
        g.box(0, 24, 5, 1, 26, 7, "window")
        g.box(5, 28, 5, 9, 30, 7, "jelly_blue.light")                     # finder scope
        g.box(9, 28, 5, 10, 30, 7, "gold")
        g.box(3, 23, 9, 6, 27, 10, "trim")                                # a badge on the side the player sees
        g.box(4, 24, 9, 5, 26, 10, "berry")
        lit(g, "jelly_blue")
    elif v == "Tube1":
        g.fill(disc(g, "x", 25, 6, 2.6, 3, 11), "gold")
        g.fill(disc(g, "x", 25, 6, 2.6, 11, 13), "gold.light")
    else:
        g.fill(disc(g, "x", 25, 6, 1.75, 4, 13), "trim")
        g.fill(disc(g, "x", 25, 6, 2.6, 13, 15), "jelly_blue")            # the lens hood stays out
        g.fill(disc(g, "x", 25, 6, 1.7, 14, 15), "glow")
