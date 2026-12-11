"""O_UpgradeStand_<n>_Lite: the cheap upgrade stand for 8 plots (about 250 tris, no Neon). Same 8 x 6 x 12 stud footprint, plinth,
posts and board as O_UpgradeStand, with the blank plate flush with the +Z face (SurfaceGui Back) at the same place. The crest
and the themed prop (1 blaster, 2 telescope, 3 paint buckets, 4 pen with coop) are plain colour-blocked boxes. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_UpgradeStand",
    "category": "prop",
    "tags": ["stand", "interactable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (16, 24, 12),
    "budget": 320,
    "variants": {"1_Lite": {}, "2_Lite": {}, "3_Lite": {}, "4_Lite": {}},
    "sockets": {"plateBack": {"face": "Back", "sizeStuds": [7, 4], "centreStuds": [0, 7, 3.0],
                              "note": "plate flush with the +Z bounding face; SurfaceGui Face = Back"},
                "standOn": "the 6 x 6 stud plinth, centred; the plinth top is 3 studs up"},
}


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"][0]
    g.chamfer_box(2, 0, 0, 14, 2, D, "stone", corner=2)
    g.chamfer_box(2, 2, 0, 14, 6, D, "stone", corner=1)
    ashlar(g, g.is_("stone"), course=2, lens=(4, 5, 3), seed=2, joint_chance=0.5)
    g.paint(region(g, 2, 5, 0, 14, 6, D), "stone.light")
    g.paint(region(g, 2, 0, 0, 14, 1, D), "stone.shade")
    for px in (1, 12):
        g.box(px, 6, 7, px + 3, 17, 11, "wood")
    boards_x(g, g.is_("wood") & (g.Y > 6), width=1, seed=3, grain=0.0)
    g.box(0, 10, 10, W, 19, 12, "bark")
    g.box(1, 11, 11, W - 1, 18, 12, "trim")                         # blank plate, flush with +Z
    g.paint(region(g, 0, 10, 10, W, 19, 11), "bark")
    g.chamfer_box(5, 19, 10, 11, 23, 12, "gold", corner=1)
    for px in (1, 12):
        g.box(px - 0, 17, 7, px + 3, 18, 11, "wood.light")                            # crest block
    g.paint(region(g, 7, 20, 10, 9, 22, 11), "gold.shade")
    if v == "1":
        g.box(4, 6, 2, 12, 12, 8, "metal")
        g.box(6, 12, 3, 10, 18, 7, "accent")
        g.box(6, 8, 0, 10, 11, 2, "metal.shade")
        g.paint(region(g, 6, 15, 3, 10, 17, 7), "accent.light")
    elif v == "2":
        g.box(5, 6, 3, 11, 12, 7, "wood")
        g.box(6, 12, 0, 10, 16, 8, "gold")
        g.box(6, 16, 0, 10, 19, 2, "metal")
        g.paint(region(g, 7, 17, 0, 9, 18, 1), "window")
    elif v == "3":
        for (bx, bz, role) in ((1, 1, "accent"), (9, 1, "flower_a"), (5, 5, "flower_b")):
            g.box(bx, 6, bz, bx + 6, 12, bz + 6, "metal")
            g.paint(region(g, bx, 11, bz, bx + 6, 12, bz + 6), role)
        g.box(7, 12, 6, 9, 21, 8, "accent")
    else:
        g.box(1, 6, 0, 15, 9, 9, "wood")
        g.paint(region(g, 2, 8, 1, 14, 9, 8), "path")
        g.box(4, 9, 2, 12, 15, 8, "wood.light")
        g.box(3, 15, 1, 13, 18, 9, "roof")
        g.paint(region(g, 7, 9, 2, 9, 13, 3), "bark.shade")
