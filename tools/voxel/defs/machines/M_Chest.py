"""M_Chest: the stage Paint Chest, 5 x 4.5 x 4 studs: too full to stay shut. The lid lifts a crack, paint bubbles up, it
drops. One light model for 80 stages: it wears each island's wood, metal and accent. Front faces -Z. Parts: Body, Goo, Lid."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Chest", (20, 20, 16), ["Body", "Goo", "Lid"], budget=700, voxel=0.25, palettes=ISLES)
MACHINE = {
    "kind": "Chest", "radius": 65, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Goo", "j": (10, 8, 8)}, {"n": "Lid", "j": (10, 9, 14.5)}],
    "spots": {"mouth": (10, 11, 4)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        g.box(1, 0, 1, 19, 9, 15, "wood")
        for x in (0, 17):                                                 # iron corners
            g.box(x, 0, 0, x + 3, 2, 16, "metal")
            g.box(x, 2, 0, x + 3, 9, 3, "metal")
            g.box(x, 2, 13, x + 3, 9, 16, "metal")
        g.box(1, 4, 1, 19, 5, 15, "wood.shade")
        g.box(1, 8, 1, 19, 9, 15, "metal.light")
        g.box(3, 8, 3, 17, 9, 13, "scorch")
        # paint has already run down the front
        for x, y in ((4, 3), (5, 2), (6, 5), (13, 4), (14, 1)):
            g.box(x, y, 0, x + 1, 9, 1, "accent")
        g.box(8, 3, 0, 12, 8, 1, "gold")
        g.box(9, 4, 0, 11, 6, 1, "ink")
    elif v == "Goo":
        g.box(3, 7, 3, 17, 9, 13, "accent")
        g.box(5, 9, 4, 14, 10, 11, "accent")
        g.box(6, 10, 5, 10, 11, 9, "accent.light")
        g.box(12, 9, 8, 15, 11, 12, "accent.light")
    else:
        g.box(0, 9, 0, 20, 11, 16, "wood")
        g.box(0, 11, 1, 20, 13, 15, "wood")
        g.box(0, 13, 3, 20, 14, 13, "wood.light")
        for x in (0, 17):
            g.paint(R(g, x, 9, 0, x + 3, 14, 16), "metal")
            g.paint(R(g, x, 13, 0, x + 3, 14, 16), "metal.light")
        g.box(8, 9, 0, 12, 14, 16, "gold")
        g.box(0, 9, 0, 20, 10, 1, "metal")
        g.box(8, 8, 0, 12, 11, 1, "gold")
