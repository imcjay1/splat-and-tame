"""M_FireRate: the Fire Rate stand (10 x 15 x 6 studs): a paint gatling on top of its engine, racing its own record into a
bucket. Two paint tanks flank the board; the plate faces +Z at the old place. Parts: Body, Gun, Rotor (barrels, slides
out with level), Lid (the vent it cools down through), Bucket, Shot (three blobs, parked inside the gun)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_FireRate", STAND, ["Body", "Gun", "Rotor", "Lid", "Bucket", "Shot"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "FireRate", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Gun", "j": (5, 21, 6)}, {"n": "Rotor", "j": (6, 25, 6), "p": "Gun"},
              {"n": "Lid", "j": (1, 28, 6), "p": "Gun"}, {"n": "Bucket", "j": (17, 20, 6)}]
             + [{"n": "Shot", "i": i, "j": (4.5, 25.5, 6.5)} for i in (1, 2, 3)],
    "spots": {"muzzle": (11, 25, 6), "hit": (17, 28, 6), "vent": (3, 28, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        stand_foot(g)
        # engine block with a grille and a warm window
        g.chamfer_box(3, 2, 2, 17, 9, 11, "orange", corner=1)
        g.box(6, 3, 10, 14, 8, 11, "scorch")
        for y in (4, 6):
            g.box(6, y, 10, 14, y + 1, 11, "orange.light")
        g.box(3, 8, 2, 17, 9, 11, "gold")
        stand_board(g, "orange")
        # the two tanks, taller than the board
        for x, role in ((0, "jelly_blue"), (18, "jelly")):
            g.box(x, 2, 4, x + 2, 18, 10, role)
            for y in (2, 9, 17):
                g.box(x, y, 4, x + 2, y + 1, 10, "metal.light" if y != 9 else "metal")
            g.box(x, 18, 5, x + 2, 19, 9, "metal")
        # deck
        g.box(2, 19, 2, 18, 20, 11, "metal")
        g.box(2, 19, 10, 18, 20, 12, "gold")
        g.box(3, 20, 4, 7, 21, 8, "scorch")
        lit(g, "orange", "jelly", "jelly_blue", foot=False)
    elif v == "Gun":
        g.box(4, 21, 5, 6, 22, 7, "metal")                                # neck
        g.chamfer_box(1, 22, 2, 8, 28, 10, "orange", corner=1)            # housing
        g.box(0, 23, 3, 1, 27, 9, "scorch")                               # back plate
        g.box(2, 23, 9, 7, 27, 10, "trim")                                # badge facing the path: a paint drop
        for y, x0, x1 in ((26, 4, 5), (25, 4, 5), (24, 3, 6), (23, 3, 6)):
            g.box(x0, y, 9, x1, y + 1, 10, "jelly")
        g.box(7, 22, 3, 8, 28, 9, "gold")
        g.box(2, 27, 3, 6, 28, 9, "glow")                                 # hot, under the lid
        lit(g, "orange")
    elif v == "Rotor":
        for y, z in ((22, 5), (22, 6), (27, 5), (27, 6), (24, 3), (25, 3), (24, 8), (25, 8)):
            g.box(5, y, z, 11, y + 1, z + 1, "metal.light" if (y + z) % 2 else "metal")
        g.fill(disc(g, "x", 25, 6, 3.2, 8, 9), "gold")
        g.fill(disc(g, "x", 25, 6, 3.2, 10, 11), "ink")
        g.box(5, 24, 5, 11, 26, 7, "scorch")
        g.box(8, 27, 5, 9, 28, 7, "jelly")                                # a mark, so the spin reads
        g.box(8, 22, 5, 9, 23, 7, "jelly")
    elif v == "Lid":
        g.box(1, 28, 2, 7, 29, 10, "orange.shade")
        g.box(2, 28, 3, 6, 29, 9, "metal")
        g.box(5, 29, 5, 6, 30, 7, "gold")
    elif v == "Bucket":
        g.fill(disc(g, "y", 17, 6, 2.9, 20, 26), "trim")
        g.fill(disc(g, "y", 17, 6, 2.9, 20, 21), "metal")
        g.fill(disc(g, "y", 17, 6, 3.0, 24, 26), "jelly")                 # brim-full and running over
        for x, z, y in ((15, 8, 22), (17, 8, 23), (19, 6, 21), (14, 5, 22), (16, 3, 21), (18, 3, 23)):
            g.box(x, y, z, x + 1, 25, z + 1, "jelly")
        g.box(16, 26, 4, 19, 27, 7, "jelly.light")
    else:
        g.box(3, 24, 5, 6, 26, 8, "jelly")
        g.box(3, 26, 5, 6, 27, 8, "jelly.light")
