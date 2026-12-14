"""H_GroupBoard_A: the "Join Kaizen Games" board for the plaza (pass 9, the R4 group perk): two timber posts on a stone
foot carrying a 10 x 8.5 stud cream panel (its words are drawn at play time on the plateFront socket by
src/Client/World/GroupBoard.luau), a Kaizen-blue header with gold trim, a pink paint splat on top and gold rivets. No
Neon. hub.json places it as a functional interactable (BuildStages adds the Prompt part; tag GroupBoard). Anchor =
foot centre; the panel faces -Z."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_GroupBoard",
    "category": "prop",
    "tags": ["hub", "board", "sign"],
    "island": "hub",
    "palettes": ["hub"],
    "voxel": 0.5,
    "size": (24, 28, 4),
    "budget": 400,
    "variants": {"A": {}},
    "sockets": {"plateFront": {"face": "Front", "sizeStuds": [10, 8.5], "centreStuds": [0, 6.25, -1.0],
                               "note": "cream panel, flush with the board's front face (z = 1 stud in front of the pivot)"}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.box(0, 0, 0, W, 1, D, "stone")
    g.paint(region(g, 0, 0, 0, W, 1, D) & (H(g, g.X, g.Y, g.Z, 3) > 0.6), "stone.light")
    for x0 in (0, W - 2):
        g.box(x0, 1, 1, x0 + 2, 24, 3, "wood")
        g.box(x0, 24, 1, x0 + 2, 25, 3, "cloth2")
    # panel frame and the cream face (front z = 0), rows 3..21 (y 1.5 to 10.5 studs): face 20 x 12 voxels = 10 x 6 studs
    g.box(1, 3, 0, W - 1, 22, 2, "wood.dark")
    g.box(2, 9, 0, W - 2, 21, 1, "trim")
    g.box(2, 4, 0, W - 2, 9, 1, "trim")
    # header strip in Kaizen blue with a gold line, on top of the panel
    g.box(1, 22, 0, W - 1, 25, 2, "accent2")
    g.paint(region(g, 1, 22, 0, W - 1, 23, 2), "cloth2")
    for (x, y) in ((2, 4), (W - 3, 4), (2, 20), (W - 3, 20)):
        g.set(x, y, 0, "gold")
    # pink paint splat on the header
    dx, dy = g.X + 0.5 - W / 2.0, g.Y + 0.5 - 25.5
    ang = np.arctan2(dy, dx)
    r = np.sqrt(dx ** 2 + dy ** 2)
    g.fill((r < 2.6 * (1 + 0.25 * np.cos(ang * 5))) & (g.Y >= 25) & (g.Z >= 0) & (g.Z < 2), "accent")
