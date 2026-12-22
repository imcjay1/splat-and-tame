"""M_PetPower: the Pet Power stand: a big paw doing bench presses. Parts: Body (gym rack), Paw (arm and pad), Bar, WeightL
and WeightR (smaller discs that slide out of the big ones as the level grows)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PetPower", (24, 32, 12), ["Body", "Paw", "Bar", "WeightL", "WeightR"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "PetPower", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Paw", "j": (12, 21, 6)}, {"n": "Bar", "j": (12, 27, 6)},
              {"n": "WeightL", "j": (12, 27, 6), "p": "Bar"}, {"n": "WeightR", "j": (12, 27, 6), "p": "Bar"}],
    "spots": {"top": (12, 29, 6)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        from voxkit.grid import VoxelGrid
        s = VoxelGrid(20, g.H, 12, seed=g.seed)                           # the shared stand frame, centred in the wider grid
        stand_foot(s)
        s.chamfer_box(3, 2, 1, 17, 9, 11, "sky", corner=1)
        # a kettlebell in relief, and rubber mats either side
        s.fill(disc(s, "z", 10, 4.5, 2.6, 10, 12), "ink.light")
        s.fill(disc(s, "z", 10, 7, 2.0, 10, 11, inner=1.0), "gold")
        s.box(9, 4, 11, 11, 5, 12, "gold")
        for x in (4, 14):
            s.box(x, 3, 10, x + 2, 8, 11, "sky.light")
        stand_board(s, "sky.shade")
        for x in (0, 17):                                                 # squat rack posts with hooks
            s.box(x, 2, 3, x + 3, 26, 6, "sky.shade")
            s.box(x, 2, 2, x + 3, 4, 10, "ink.light")
            for y in range(6, 24, 4):
                s.box(x + 1, y, 5, x + 2, y + 1, 6, "ink")
            s.box(x, 25, 3, x + 3, 26, 8, "gold")
            s.box(x, 26, 7, x + 3, 27, 8, "gold")
        s.box(2, 19, 2, 18, 20, 11, "ink.light")
        s.box(2, 19, 11, 18, 20, 12, "gold")
        lit(s, "sky", foot=False)
        g.paste(s, 2, 0, 0)
    elif v == "Paw":
        g.box(10, 14, 4, 14, 22, 8, "sky")                                # forearm, goes down behind the board
        g.box(9, 20, 3, 15, 22, 9, "gold")                                # wrist band
        g.chamfer_box(7, 22, 3, 17, 28, 9, "sky", corner=1)
        g.fill(disc(g, "z", 12, 24, 2.4, 9, 10), "jelly")                 # the big pad
        for x, y in ((7, 26), (10, 27), (13, 27), (15, 26)):              # toes over the bar
            g.box(x, y, 8, x + 2, y + 2, 10, "sky.light")
            g.box(x, y, 10, x + 2, y + 1, 11, "jelly")
        lit(g, "sky", foot=False)
    elif v == "Bar":
        g.box(2, 26, 5, 22, 28, 7, "metal.light")
        for x, c in ((2, 3), (19, 20)):
            g.fill(disc(g, "x", 27, 6, 4.6, x, x + 3), "ink.light")
            g.fill(disc(g, "x", 27, 6, 4.9, c, c + 1), "jelly")            # a pink tyre round each disc
        for x in (0, 22):
            g.box(x, 26, 5, x + 2, 28, 7, "gold")
    else:
        x = 2 if v == "WeightL" else 20
        g.fill(disc(g, "x", 27, 6, 3.5, x, x + 2), "sky.light")
        g.fill(disc(g, "x", 27, 6, 1.6, x, x + 2), "gold")
