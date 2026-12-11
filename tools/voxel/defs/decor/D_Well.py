"""Wells: A stone well with a little gabled roof, winch and bucket; B low open well with a rope-and-pulley arm;
C wishing well with a pointed pyramid roof and a gold coin glinting in the water. Water is a Glass part.
Footprint 9 x 9 studs, 8 to 14 studs tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Well", "category": "prop", "tags": ["decor", "well", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (20, 30, 20),
        "variants": {"A": {}, "B": {}, "C": {}}}


def ring_well(g, c, r, y1, water_y):
    g.chamfer_box(c - r, 0, c - r, c + r, y1, c + r, "stone", corner=3)
    inner = r - 3
    g.chamfer_box(c - inner, 2, c - inner, c + inner, y1 + 1, c + inner, None, corner=2)
    g.box(c - inner + 1, water_y - 1, c - inner + 1, c + inner - 1, water_y, c + inner - 1, "water")
    g.box(c - inner, 2, c - inner, c + inner, water_y - 1, c + inner, "stone.shade")
    m = g.is_("stone")
    g.bricks(m, ("stone", "stone.light", "stone.shade"), length=3, height=1)
    g.paint(m & (g.Y == y1 - 1), "stone.light")
    g.paint(m & (g.Y < 2), "stone.shade")


def build(g, ctx):
    v = variant(ctx)
    c = 10
    if v == "A":
        ring_well(g, c, 7, 8, 6)
        for x in (c - 7, c + 5):  # posts
            post(g, x, c - 1, 8, 22, 2, "bark")
        g.box(c - 6, 15, c - 1, c + 6, 17, c + 1, "bark")  # crossbeam (winch axle)
        g.box(c - 3, 15, c - 2, c + 3, 17, c + 2, "bark.light")  # winch drum
        g.box(c + 5, 15, c + 1, c + 8, 16, c + 2, "metal")   # crank
        g.box(c + 7, 12, c + 1, c + 8, 16, c + 2, "metal")
        g.box(c - 1, 8, c - 1, c + 1, 15, c, "trim")        # rope
        g.box(c - 2, 6, c - 2, c + 2, 8, c + 2, "wood")      # bucket
        g.box(c - 2, 8, c - 2, c + 2, 9, c + 2, "metal")
        # roof: steps along Z (ridge along X)
        for i in range(6):
            y = 22 + i
            g.box(c - 8, y, 4 + i, c + 8, y + 1, 7 + i, "roof") if i < 5 else None
            g.box(c - 8, y, 16 - i - 3 + 0, c + 8, y + 1, 16 - i, "roof") if i < 5 else None
        g.box(c - 8, 27, c - 3, c + 8, 28, c + 3, "roof")
        g.box(c - 9, 28, c - 1, c + 9, 29, c + 1, "trim")
        g.paint(g.is_("roof") & (g.Y % 2 == 0), "roof.light")
        g.paint(g.is_("roof") & (g.Y == 22), "roof.shade")
    elif v == "B":
        ring_well(g, c, 8, 7, 5)
        g.chamfer_box(c - 9, 0, c - 9, c + 9, 1, c + 9, "grass", corner=3) if False else None
        post(g, c + 6, c - 1, 7, 24, 2, "bark")
        g.box(c - 2, 23, c - 1, c + 8, 25, c + 1, "bark")  # arm over the well
        g.box(c - 2, 21, c - 1, c - 1, 23, c + 1, "bark.shade")
        g.box(c - 3, 22, c - 1, c - 2, 23, c + 1, "metal")
        g.box(c - 3, 14, c, c - 2, 22, c + 1, "trim")      # rope
        g.box(c - 5, 11, c - 2, c - 1, 14, c + 2, "wood")  # bucket hanging, slightly out
        g.box(c - 5, 14, c - 2, c - 1, 15, c + 2, "metal")
        g.box(c + 5, 7, c - 2, c + 9, 8, c + 2, "stone")   # stone
        g.box(c + 5, 15, c - 1, c + 8, 17, c + 2, "stone") if False else None
        g.box(c + 7, 22, c - 1, c + 9, 25, c + 1, "stone") if False else None
    else:
        ring_well(g, c, 6, 9, 7)
        for sx in (-1, 1):
            post(g, c + sx * 5 - (1 if sx < 0 else 0) - (0 if sx < 0 else 1) + 0, c - 1, 9, 21, 2, "wood")
        # pyramid roof
        for i in range(8):
            r = 8 - i
            g.chamfer_box(c - r, 21 + i, c - r, c + r, 22 + i, c + r, "roof", corner=1 if r > 2 else 0)
        g.paint(g.is_("roof") & (g.Y % 2 == 1), "roof.light")
        g.paint(g.is_("roof") & (g.Y == 21), "roof.shade")
        g.box(c - 1, 29, c - 1, c + 1, 30, c + 1, "gold") if False else None
        g.set(c, 29, c, "gold")
        g.box(c - 1, 12, c - 1, c + 1, 14, c, "gold") if False else None
        g.box(c - 2, 9, c - 3, c + 2, 10, c - 2, "gold") if False else None
        g.set(c - 3, 7, c - 1, "gold.light")  # coin in the water (sits on the water surface)
        g.set(c - 2, 7, c - 1, "gold")
        g.set(c + 2, 7, c + 1, "gold")
