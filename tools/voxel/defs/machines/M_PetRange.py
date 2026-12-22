"""M_PetRange: the Pet Range stand: a scout pup in a red and white watchtower. A ring pings out over the lawn and the pup's
ears prick at whatever comes back. Parts: Body (tower), Head, EarL, EarR, Ring (scales out)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PetRange", (20, 32, 12), ["Body", "Head", "EarL", "EarR", "Ring"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "PetRange", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Head", "j": (10, 21, 6)}, {"n": "EarL", "j": (5.5, 27.5, 6), "p": "Head"},
              {"n": "EarR", "j": (14.5, 27.5, 6), "p": "Head"}, {"n": "Ring", "j": (10, 21.5, 6)}],
    "spots": {"head": (10, 24, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        stand_foot(g)
        # a lighthouse foot: red and white courses, narrowing, with a lit porthole
        g.chamfer_box(3, 2, 1, 17, 9, 11, "snow", corner=2)
        g.paint(R(g, 0, 4, 0, 20, 6, 12) & g.is_("snow"), "berry")
        g.fill(disc(g, "z", 10, 5.5, 2.6, 10, 11), "gold")
        g.fill(disc(g, "z", 10, 5.5, 1.6, 10, 12), "glow")
        stand_board(g, "berry")
        for x in (0, 18):                                                 # signal lamps on striped poles
            for k, y in enumerate(range(2, 18, 2)):
                g.box(x, y, 6, x + 2, y + 2, 8, "berry" if k % 2 else "snow")
            g.box(x, 18, 5, x + 2, 19, 9, "gold")
        g.chamfer_box(1, 19, 0, 19, 20, 12, "snow", corner=2)             # gallery
        for x in range(2, 18, 3):
            g.box(x, 20, 11, x + 1, 22, 12, "berry")
        g.box(2, 21, 11, 18, 22, 12, "snow")
        g.fill(disc(g, "y", 10, 6, 3.6, 20, 21), "berry.dark")
        lit(g, "berry", foot=False)
    elif v == "Head":
        g.chamfer_box(6, 21, 2, 14, 28, 10, "wood.light", corner=1, top=1)
        g.box(6, 21, 2, 14, 22, 10, "berry")                              # scarf
        g.box(8, 21, 10, 10, 22, 11, "berry.light")
        g.box(8, 22, 9, 12, 25, 11, "trim")                               # muzzle
        g.box(9, 24, 10, 11, 25, 12, "ink")
        g.box(7, 25, 9, 8, 27, 10, "ink")                                 # eyes
        g.box(12, 25, 9, 13, 27, 10, "ink")
        g.box(7, 26, 9, 8, 27, 10, "snow")
        g.box(12, 26, 9, 13, 27, 10, "snow")
        g.box(9, 25, 9, 11, 28, 10, "trim")
        g.box(8, 28, 4, 12, 30, 8, "berry")                               # scout cap
        g.box(8, 28, 8, 12, 29, 10, "berry.dark")
        g.box(9, 30, 5, 11, 31, 7, "gold")
        lit(g, "wood.light", foot=False)
    elif v in ("EarL", "EarR"):
        g.box(4, 22, 4, 6, 28, 8, "bark.light")                           # hangs down; pricks up from the top corner
        g.box(5, 27, 4, 7, 29, 8, "bark.light")
        g.box(4, 22, 4, 6, 23, 8, "bark")
        if v == "EarR":
            g.data[:] = g.data[::-1].copy()
    else:
        g.fill(disc(g, "y", 10, 6, 5.9, 21, 22, inner=4.8), "glow")
