"""H_House_A / B / C: a set of three small houses for the hub's edges. A = timber cottage with a gable and a flower box,
B = stone cottage with a round turret and a steep cone roof, C = tall narrow townhouse with a balcony and a side-on
gable. About 10 x 10 studs, 10-14 studs tall. Door on the front (-Z), lit windows, chimneys. Walls are chunky and
the roofs differ in silhouette so a row of all three reads as a village. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_House",
    "category": "building",
    "tags": ["house", "hub", "solid"],
    "island": "hub",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: {"A": (24, 28, 22), "B": (26, 36, 22), "C": (20, 40, 20)}[p["variant"]],
    "budget": 2500,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def door(g, cx, w, h, z=0):
    g.box(cx - w // 2, 3, z, cx + w // 2, 3 + h, z + 2, None)
    g.box(cx - w // 2, 3, z + 2, cx + w // 2, 2 + h, z + 3, "bark")
    g.chamfer_box(cx - w // 2, 2 + h, z + 2, cx + w // 2, 3 + h, z + 3, "bark", corner=1)
    g.set(cx + w // 2 - 2, 3 + h // 2, z + 2, "gold")


def window(g, x, y, w, h, z=0, lit=True):
    g.box(x, y, z, x + w, y + h, z + 2, None)
    g.box(x, y, z + 2, x + w, y + h, z + 3, "window")
    g.box(x - 1, y - 1, z, x, y + h + 1, z + 1, "trim")
    g.box(x + w, y - 1, z, x + w + 1, y + h + 1, z + 1, "trim")
    g.box(x - 1, y + h, z, x + w + 1, y + h + 1, z + 1, "trim")
    g.box(x - 1, y - 1, z, x + w + 1, y, z + 1, "trim")


def build(g, ctx):
    W, Hh, D = g.shape
    v = ctx.params["variant"]
    if v == "A":
        g.chamfer_box(0, 0, 0, W, 3, D, "stone", corner=1)
        g.box(2, 3, 2, W - 2, 15, D - 2, "wood")
        boards_x(g, g.is_("wood"), width=2, seed=5, grain=0.06) if False else boards_y(g, g.is_("wood"), width=2, seed=5, grain=0.06)
        door(g, 8, 6, 9, 0) if False else None
        ridge = gable_roof_x(g, 0, W, 0, D, 15, over=1, thick=2, wall_role="wood")
        roof = g.is_("roof")
        shingles(g, roof, 15, tile=3, rows=2, seed=2)
        g.paint(roof & (g.Y == 15), "roof.shade")
        door(g, 8, 6, 9, 2)
        window(g, 15, 7, 4, 4, 2)
        g.box(14, 5, -0, 20, 6, 2, "wood") if False else None
        g.box(13, 5, 1, 21, 7, 3, "wood")                                   # flower box under window
        g.paint(region(g, 13, 6, 1, 21, 7, 3), "leaf")
        g.paint(region(g, 13, 6, 1, 21, 7, 3) & (H(g, g.X, g.Y, g.Z, 3) > 0.4), "flower_a")
        # chimney
        g.box(W - 8, 14, D - 9, W - 4, 24, D - 5, "stone")
        ashlar(g, region(g, W - 8, 14, D - 9, W - 4, 24, D - 5) & g.is_("stone"), course=2, lens=(3, 4), seed=3, joint_chance=0.5)
        g.box(W - 9, 24, D - 10, W - 3, 25, D - 4, "stone.light")
        lantern(g, 3, 8, 0, size=2) if False else None
        g.paint(g.is_("stone") & (g.Y < 3), "stone")
        ashlar(g, g.is_("stone") & (g.Y < 3), course=2, lens=(4, 5), seed=2, joint_chance=0.5)
    elif v == "B":
        # stone round-ish cottage: main block + turret
        g.chamfer_box(0, 0, 0, 18, 3, D, "stone", corner=1)
        g.chamfer_box(2, 3, 2, 16, 16, D - 2, "stone", corner=1)
        gable_roof_x(g, 0, 18, 0, D, 16, over=1, thick=2, wall_role="stone")
        shingles(g, g.is_("roof"), 16, tile=3, rows=2, seed=7)
        # turret
        g.cylinder(20, 11, 5.5, 0, 3, "stone")
        g.cylinder(20, 11, 5.0, 3, 26, "stone")
        for i in range(11):
            g.cylinder(20, 11, 6.5 - i * 0.62, 26 + i, 27 + i, "roof")
        g.box(19, 37 - 1, 10, 21, 37, 12, "gold") if False else None
        g.box(20, 37, 11, 21, 40, 12, "bark") if False else None
        ashlar(g, g.is_("stone"), course=3, lens=(4, 6, 3), seed=8, joint_chance=0.4)
        g.paint(g.is_("stone") & (g.Y < 3), "stone.shade")
        door(g, 8, 6, 9, 2)
        window(g, 12, 8, 3, 5, 2)
        g.box(19, 14, 4, 21, 19, 6, "window")                                # turret slit window (front)
        g.paint(g.is_("roof") & (g.Y % 3 == 0), "roof.light")
        g.paint(g.is_("roof") & (g.Y >= 34), "roof.shade")
        moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 12), role="grass", chance=0.15, seed=4)
    else:
        g.chamfer_box(0, 0, 0, W, 3, D, "stone", corner=1)
        g.box(2, 3, 2, W - 2, 30, D - 2, "wood")
        boards_y(g, g.is_("wood"), width=2, seed=9, grain=0.05)
        # side-on gable: ridge along Z
        for i in range(9):
            g.box(1 + i, 30 + i, 0, W - 1 - i, 31 + i, D, "roof")
        g.paint(g.is_("roof"), "roof")
        shingles(g, g.is_("roof"), 30, tile=3, rows=2, seed=11)
        # gable face wall at the front, painted trim band
        g.box(2, 30, 2, W - 2, 33, D - 2, "wood") if False else None
        door(g, 10, 6, 9, 2)
        window(g, 4, 16, 3, 4, 2)
        window(g, 13, 16, 3, 4, 2)
        window(g, 8, 25, 4, 4, 2) if False else None
        # balcony at the first floor
        g.box(3, 13, -0 if False else 0, W - 3, 14, 4, "wood.light") if False else None
        g.box(1, 11, 0, W - 1, 12, 4, "wood.light")
        for x in range(1, W - 1, 4):
            g.box(x, 12, 0, x + 1, 16, 1, "wood")
        g.box(1, 16, 0, W - 1, 17, 1, "wood.light")
        g.box(1, 12, 0, 2, 17, 4, "wood.light") if False else None
        g.box(6, 24, 0, 14, 28, 2, "wood") if False else None
        window(g, 8, 24, 4, 4, 2)
        g.box(W - 7, 28, D - 8, W - 3, 40, D - 4, "stone")
        ashlar(g, region(g, W - 7, 28, D - 8, W - 3, 40, D - 4) & g.is_("stone"), course=2, lens=(3, 4), seed=3, joint_chance=0.5)
        g.paint(g.is_("stone") & (g.Y < 3), "stone.shade")
        lantern(g, 2, 14, 0, size=2) if False else None
    g.paint(g.is_("roof") & (g.Y % 3 == 0), "roof.light") if v != "B" else None
