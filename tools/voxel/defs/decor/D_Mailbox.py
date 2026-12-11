"""Mailboxes: A arched-top post box with a flag, B round-topped pillar box in the island's roof colour with a gold
slot, C house-shaped mailbox with a flower patch at its foot. 5 studs wide, 12 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Mailbox", "category": "prop", "tags": ["decor", "mailbox"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 26, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 6
    if v == "A":
        post(g, cx - 1, cz - 1, 0, 13, 2, "bark")
        g.chamfer_box(cx - 4, 0, cz - 3, cx + 4, 2, cz + 3, "stone", corner=1)
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
        g.box(cx - 5, 13, cz - 3, cx + 5, 19, cz + 3, "flower_b") if False else None
        g.chamfer_box(cx - 5, 13, cz - 3, cx + 5, 18, cz + 3, "roof", corner=0)
        g.box(cx - 4, 18, cz - 3, cx + 4, 19, cz + 3, "roof")
        g.box(cx - 2, 19, cz - 3, cx + 2, 20, cz + 3, "roof")
        g.paint(g.is_("roof") & (g.Y >= 18), "roof.light")
        g.box(cx - 3, 14, cz - 4, cx + 3, 17, cz - 3, "roof.shade")  # door (front)
        g.box(cx - 2, 15, cz - 4, cx + 2, 16, cz - 3, "ink")
        g.set(cx + 2, 16, cz - 4, "gold")
        # flag on the right side
        g.box(cx + 5, 14, cz - 1, cx + 6, 21, cz, "metal")
        g.box(cx + 6, 19, cz - 1, cx + 9, 22, cz, "cloth")
    elif v == "B":
        g.chamfer_box(cx - 5, 0, cz - 5, cx + 5, 2, cz + 5, "stone", corner=1)
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
        g.chamfer_box(cx - 4, 2, cz - 4, cx + 4, 18, cz + 4, "roof", corner=2)
        for i, (y, r) in enumerate(((18, 3), (19, 2))):
            g.chamfer_box(cx - r, y, cz - r, cx + r, y + 1, cz + r, "roof", corner=1)
        g.box(cx - 1, 20, cz - 1, cx + 1, 22, cz + 1, "gold")
        g.paint(g.is_("roof") & (g.Y > 16), "roof.light")
        g.paint(g.is_("roof") & (g.Y < 4), "roof.shade")
        g.box(cx - 3, 12, cz - 5, cx + 3, 13, cz - 4, "ink")      # slot
        g.box(cx - 4, 11, cz - 5, cx + 4, 12, cz - 4, "gold") if False else None
        g.box(cx - 4, 14, cz - 5, cx + 4, 15, cz - 4, "gold")
        g.box(cx - 4, 7, cz - 5, cx + 4, 8, cz - 4, "gold")
        g.box(cx - 2, 8, cz - 5, cx + 2, 11, cz - 4, "roof.shade") if False else None
    else:
        post(g, cx - 1, cz - 1, 2, 12, 2, "bark")
        g.chamfer_box(cx - 4, 0, cz - 4, cx + 4, 2, cz + 4, "stone", corner=1)
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
        wood_box(g, cx - 4, 12, cz - 3, cx + 4, 18, cz + 3, "cloth", axis="x", width=1, seed=2)
        for i in range(4):
            g.box(cx - 5, 18 + i, cz - 3 + i, cx + 5, 19 + i, cz + 3 - i, "roof") if (cz - 3 + i) < (cz + 3 - i) else None
        g.paint(g.is_("roof") & (g.Y % 2 == 1), "roof.light")
        g.box(cx - 1, 13, cz - 4, cx + 1, 16, cz - 3, "bark")       # little door
        g.set(cx + 1, 14, cz - 4, "gold")
        for x, hc in ((cx - 4, "flower_a"), (cx + 2, "flower_b"), (cx - 2, "cloth")):
            flower(g, x, 2, cz - 5, 3, hc, "gold", leaf=False)
        g.set(cx + 3, 2, cz - 5, "leaf"); g.set(cx + 3, 3, cz - 5, "leaf.light")
        flower(g, cx + 4, 2, cz - 2, 2, "flower_a", "gold", leaf=False)
