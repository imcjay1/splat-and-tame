"""M_PenSpace: the Pen Space stand: a pen that is always one animal too small. A round little pup bumps the fence and the
fence gives way. Parts: Body (barn front, lawn, back fence), FenceL, FenceR (telescoping), Pup."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PenSpace", STAND, ["Body", "FenceL", "FenceR", "Pup"], budget=900, palettes=ISLES)
MACHINE = {
    "kind": "PenSpace", "radius": 75, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "FenceL", "j": (5, 20, 6)}, {"n": "FenceR", "j": (15, 20, 6)}, {"n": "Pup", "j": (10, 20, 6)}],
    "spots": {"pup": (10, 23, 6)},
}


def pup(g, x, y, z, fur="trim", mark="orange", face=1):
    """A chubby 6 x 6 x 6 pup facing +Z, feet at y."""
    g.chamfer_box(x - 3, y + 1, z - 3, x + 3, y + 6, z + 3, fur, corner=1, top=1)
    g.box(x - 3, y, z - 2, x - 1, y + 1, z + 2, mark)
    g.box(x + 1, y, z - 2, x + 3, y + 1, z + 2, mark)
    g.box(x - 3, y + 5, z - 1, x - 1, y + 8, z + 1, mark)                  # ears
    g.box(x + 1, y + 5, z - 1, x + 3, y + 8, z + 1, mark)
    g.box(x - 2, y + 3, z + 2, x - 1, y + 5, z + 3, "ink")                 # eyes
    g.box(x + 1, y + 3, z + 2, x + 2, y + 5, z + 3, "ink")
    g.box(x - 1, y + 2, z + 2, x + 1, y + 3, z + 3, "jelly")               # nose
    g.box(x - 1, y + 2, z - 4, x + 1, y + 4, z - 3, mark)                  # tail


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        stand_foot(g)
        # barn front: planks, a round-topped door, lime trim
        g.chamfer_box(2, 2, 1, 18, 9, 11, "wood", corner=1)
        for x in range(3, 17, 3):
            g.box(x, 2, 10, x + 1, 9, 11, "wood.shade")
        g.box(7, 2, 10, 13, 8, 11, "jelly_lime")
        g.box(8, 2, 10, 12, 7, 12, "bark.shade")
        g.box(8, 2, 11, 12, 7, 12, None)
        g.box(8, 2, 10, 12, 3, 12, "path")                                # straw spilling out
        g.box(6, 2, 11, 9, 3, 12, "gold")
        stand_board(g, "wood", edge="jelly_lime")
        for x in (0, 18):                                                 # gate posts with lime caps
            g.box(x, 2, 4, x + 2, 18, 7, "wood.shade")
            g.box(x, 18, 3, x + 2, 19, 8, "jelly_lime")
            g.box(x, 9, 3, x + 2, 11, 8, "wood.light")
        g.box(1, 18, 1, 19, 19, 12, "soil")
        g.box(0, 19, 0, 20, 20, 12, "grass")                              # the lawn on top
        for x, z in ((1, 10), (6, 11), (12, 11), (18, 9), (3, 1), (16, 1)):
            g.box(x, 18, z, x + 2, 20, z + 1, "grass.shade")
        for x in (6, 13):                                                 # back fence, does not move
            g.box(x, 20, 0, x + 1, 25, 1, "jelly_lime")
        g.box(6, 21, 0, 14, 22, 1, "wood.light")
        g.box(6, 23, 0, 14, 24, 1, "wood.light")
        lit(g, "wood", foot=False)
    elif v == "FenceL" or v == "FenceR":
        k = 0 if v == "FenceL" else 1
        for z in (1, 5, 10):                                              # side panel
            g.box(4, 20, z, 5, 26 if z != 5 else 25, z + 1, "jelly_lime")
        g.box(4, 21, 1, 5, 22, 11, "wood.light")
        g.box(4, 23, 1, 5, 24, 11, "wood.light")
        g.box(3, 25, 9, 6, 26, 12, "jelly_lime.light")
        zf = 10 + k                                                       # front rails slide past the other side's
        g.box(4, 21, zf, 14, 22, zf + 1, "wood.light" if k else "wood")
        g.box(13, 20, zf, 14, 23, zf + 1, "jelly_lime")
        g.box(8, 20, zf, 9, 23, zf + 1, "jelly_lime")
        if k:
            g.data[:] = g.data[::-1].copy()
    else:
        pup(g, 10, 20, 6)
        lit(g, "trim", foot=False)
