"""M_PaintStrength: the Paint Power stand: a press that squeezes a fat blob of paint out sideways. Parts: Body (frame,
hopper, pipe), Ram, Blob, Squirt (left and right), Weight (gold discs that climb the ram as the level grows)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PaintStrength", (20, 34, 12), ["Body", "Ram", "Blob", "SquirtL", "SquirtR", "Weight"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "PaintStrength", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Ram", "j": (10, 24, 6)}, {"n": "Blob", "j": (10, 20, 6)},
              {"n": "SquirtL", "j": (10, 21, 6)}, {"n": "SquirtR", "j": (10, 21, 6)}]
             + [{"n": "Weight", "i": i, "j": (10, 29, 6)} for i in (1, 2)],
    "spots": {"squeeze": (10, 21, 9)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        stand_foot(g)
        # a paint pipe runs down from the anvil and drips a splat across the front
        g.chamfer_box(3, 2, 1, 17, 9, 10, "trim", corner=1)
        splat(g, "z", 10, 5, 4.6, 10, 11, "jelly", seed=0.7)
        g.box(9, 5, 10, 11, 9, 12, "jelly")
        g.box(8, 4, 11, 10, 6, 12, "jelly.light")
        stand_board(g, "jelly")
        for x in (0, 17):                                                 # the press frame: tall pink posts
            g.box(x, 2, 3, x + 3, 29, 9, "jelly")
            g.box(x, 2, 3, x + 3, 4, 9, "metal")
            g.box(x, 12, 3, x + 3, 13, 9, "metal.light")
            g.box(x + 1, 5, 8, x + 2, 11, 9, "gold")
            g.box(x + 1, 14, 8, x + 2, 27, 9, "gold")
        g.chamfer_box(0, 28, 1, 20, 31, 11, "jelly", corner=1)            # crossbeam
        g.box(1, 29, 10, 19, 30, 11, "gold")
        g.box(3, 19, 2, 17, 20, 11, "metal")                              # anvil
        g.box(4, 19, 11, 16, 20, 12, "metal.light")
        lit(g, "jelly", foot=False)
    elif v == "Ram":
        g.box(4, 23, 3, 16, 25, 9, "metal")
        g.box(4, 24, 3, 16, 25, 9, "metal.light")
        g.box(4, 23, 8, 16, 24, 9, "gold")
        g.box(8, 25, 4, 12, 32, 8, "ink.light")
        g.box(9, 25, 7, 11, 32, 8, "metal.light")
        g.box(8, 32, 4, 12, 34, 8, "gold")
    elif v == "Blob":
        g.fill(disc(g, "y", 10, 6, 5.4, 20, 21, ), "jelly")
        g.box(5, 20, 3, 15, 22, 9, "jelly")
        g.box(6, 22, 4, 14, 23, 8, "jelly.light")
        g.box(6, 21, 8, 9, 22, 9, "jelly.light")
    elif v in ("SquirtL", "SquirtR"):
        g.box(5, 20, 4, 9, 22, 9, "jelly")                                # a tongue of paint: it comes out toward the path
        g.box(6, 20, 3, 8, 21, 10, "jelly")
        g.box(6, 21, 6, 8, 22, 9, "jelly.light")
        if v == "SquirtR":
            g.data[:] = g.data[::-1].copy()
    else:
        g.fill(disc(g, "y", 10, 6, 3.9, 29, 31), "gold")
        g.fill(disc(g, "y", 10, 6, 3.9, 29, 30), "gold.dark")
