"""H_EggShop_A: the hub egg shop, 26 x 22 studs footprint, 14 studs tall. Plank cottage with a stone footing, an open
serving front (-Z) under a striped awning, a counter with a row of coloured eggs, a hanging lantern each side, a shingled
gable roof with chimney and a blank fascia plate above the awning for a SurfaceGui name board (flush with the front
bounding face of the roof gable). Front faces -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_EggShop",
    "category": "building",
    "tags": ["shop", "hub", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (52, 44, 44),
    "budget": 3500,
    "variants": {"A": {}},
    "sockets": {"plateFront": {"face": "Front", "sizeStuds": [14, 2.5], "centreStuds": [0, 13.25, -11],
                               "note": "fascia board, flush with front bounding face"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    # footing and floor
    g.chamfer_box(0, 0, 0, W, 3, D, "stone", corner=1)
    ashlar(g, g.is_("stone"), course=2, lens=(5, 7, 4), seed=21, joint_chance=0.5)
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    # walls (back + sides), open front on the lower storey
    g.box(2, 3, 8, W - 2, 22, D - 2, "wood")
    g.box(4, 3, 10, W - 4, 22, D - 4, None)                                  # hollow interior
    g.box(2, 3, 0 + 2, 6, 22, 10, "wood")                                    # left front post/wall
    g.box(W - 6, 3, 2, W - 2, 22, 10, "wood")
    g.box(2, 3, 2, 4, 22, D - 2, "wood")
    g.box(W - 4, 3, 2, W - 2, 22, D - 2, "wood")
    g.box(6, 3, 2, W - 6, 4, 10, "wood")                                    # stays open: just the sill
    boards_y(g, g.is_("wood") & (g.Y >= 3), width=2, seed=23, grain=0.15)
    # counter
    g.box(8, 3, 4, W - 8, 11, 7, "wood.light")
    g.box(7, 11, 3, W - 7, 12, 8, "bark")
    g.paint(region(g, 8, 3, 4, W - 8, 11, 7) & g.is_("wood.light"), "wood")
    for x in range(10, W - 10, 5):
        g.paint(region(g, x, 4, 4, x + 1, 11, 5), "bark")
    # eggs on the counter, coloured, 2x3x2 each
    cols = ["flower_a", "flower_b", "accent", "gold", "flower_a", "accent", "flower_b", "gold"]
    n = 0
    for x in range(10, W - 10, 4):
        c = cols[n % len(cols)]
        n += 1
        g.box(x, 12, 4, x + 2, 14, 6, c)
        g.set(x, 14, 4, c) if False else None
        g.box(x, 12, 4, x + 1, 14, 5, c + ".light" if "." not in c else c)
    # back shelf with a few tall eggs
    for x in range(8, W - 8, 8):
        g.box(x, 13, D - 6, x + 3, 17, D - 4, "wood.light")
        g.box(x, 17, D - 6, x + 3, 18, D - 4, "accent")
    # awning: striped slope over the front
    for i in range(6):
        y = 21 - i
        z = i * 1
        for x in range(0, W):
            c = "accent" if (x // 4) % 2 == 0 else "cloth"
            g.box(x, y, z, x + 1, y + 1, z + 1, c) if False else None
    for x in range(0, W):
        c = "accent" if (x // 4) % 2 == 0 else "trim"
        g.box(x, 18, 0, x + 1, 19, 2, c)
        g.box(x, 19, 1, x + 1, 20, 4, c)
        g.box(x, 20, 3, x + 1, 21, 6, c)
        g.box(x, 21, 5, x + 1, 22, 9, c)
    for x in range(0, W, 4):                                                  # scalloped valance
        if (x // 4) % 2 == 0:
            g.box(x + 1, 17, 0, x + 3, 18, 1, "accent")
    # posts holding up the awning
    for x in (1, W - 3):
        g.box(x, 3, 1, x + 2, 18, 3, "wood")
        g.box(x, 3, 1, x + 2, 4, 3, "stone")
    # gable roof (ridge along X): set back behind the awning, pitch 1:2 so it stays low, small eave on the sides only
    for i in range(12):
        y = 22 + i
        z0, z1 = 8 + i * 2, D - 2 - i * 2
        if z1 - z0 < 2:
            g.box(0, y, z0, W, y + 1, max(z1, z0 - 0), "roof") if z1 > z0 else None
            break
        g.box(0, y, z0, W, y + 1, z1, "roof")
    roof = g.is_("roof")
    shingles(g, roof, 22, tile=4, rows=2, seed=3)
    g.paint(roof & (g.Y % 3 == 0), "roof.light")
    # front gable wall in plank, so the roof end reads as a gable rather than a slab
    for i in range(12):
        y = 22 + i
        z0 = 8 + i * 2
        if z0 > D - 6:
            break
    # blank fascia board standing on two posts in front of the roof, flush with z = 0
    for x in (12, W - 14):
        g.box(x, 18, 1, x + 2, 24, 3, "wood")
    g.box(10, 23, 0, W - 10, 30, 2, "bark")
    g.box(12, 24, 0, W - 12, 29, 1, "trim")
    g.box(10, 30, 0, W - 10, 31, 2, "bark.light")
    for (x, y) in ((11, 24), (W - 12, 24), (11, 28), (W - 12, 28)):
        g.set(x, y, 0, "gold")
    # chimney
    g.box(W - 12, 28, D - 14, W - 6, 40, D - 8, "stone")
    ashlar(g, region(g, W - 12, 28, D - 14, W - 6, 40, D - 8) & g.is_("stone"), course=2, lens=(3, 4), seed=5, joint_chance=0.5)
    g.box(W - 13, 40, D - 15, W - 5, 41, D - 7, "stone.light")
    # lanterns on the awning posts
    lantern(g, 1, 14, 4, size=2)
    lantern(g, W - 3, 14, 4, size=2)
    # flowers by the doorway
    for x in (4, W - 6):
        g.box(x, 3, 0, x + 2, 4, 2, "grass")
        g.set(x, 4, 0, "flower_a")
        g.set(x + 1, 4, 1, "flower_b")
