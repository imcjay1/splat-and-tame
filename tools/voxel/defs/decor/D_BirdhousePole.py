"""Birdhouse pole clusters: A tall pole with three birdhouses at different heights, B pole with a hanging feeder and a
nest box, C twin poles with a rope bridge of perches. Pole at most 9 studs tall; front (-Z) holes."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_BirdhousePole", "category": "prop", "tags": ["decor", "birdhouse", "pole"], "island": "any",
        "islands": ISL, "size": lambda p, t: (24, 18, 16) if p["variant"] == "C" else (16, 18, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def house(g, x, y, z, w, h, body, roof):
    g.box(x, y, z, x + w, y + h, z + w, body)
    g.box(x + w // 2 - 1, y + 1, z - 1, x + w // 2 + 1, y + 3, z, "ink")
    for r in range(3):
        g.box(x - 1 + r, y + h + r, z - 1, x + w + 1 - r, y + h + r + 1, z + w + 1, roof if r != 1 else roof + ".light")
    g.set(x + w // 2, y + 1, z - 1, "wood")
    g.box(x + w // 2 - 1, y, z - 2, x + w // 2 + 1, y + 1, z, "bark")                       # perch


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = 8
    g.chamfer_box(cx - 3, 0, 6, cx + 3, 2, 12, "soil", corner=1)
    if v != "C":
        post(g, cx - 1, 8, 2, 16, 2, "bark")
        g.box(cx - 2, 16, 7, cx + 2, 17, 11, "bark.light")
    if v == "A":
        house(g, 1, 11, 7, 5, 3, "cloth", "roof")
        house(g, 10, 7, 7, 5, 4, "flower_a", "cloth2")
        house(g, 5, 2, 6, 4, 3, "accent2", "roof") if False else None
        g.box(6, 13, 8, cx - 1, 14, 10, "bark") ; g.box(cx + 1, 9, 8, 10, 10, 10, "bark")
    elif v == "B":
        house(g, 9, 8, 7, 5, 4, "cloth2", "flower_a")
        g.box(cx - 1, 10, 6, cx + 1, 14, 8, "bark") if False else None
        g.box(1, 12, 8, 7, 13, 10, "bark")                                                   # arm
        g.box(2, 7, 8, 3, 12, 9, "metal.shade") if False else g.box(2, 6, 8, 3, 12, 9, "cloth.shade")
        g.box(1, 3, 7, 5, 8, 11, "glass") if False else None
        g.box(0, 5, 7, 6, 6, 11, "wood.shade")
        g.box(1, 6, 7, 5, 11, 11, "water"); g.box(1, 7, 8, 5, 10, 10, "gold")
        g.box(0, 11, 7, 6, 12, 11, "roof")
    else:
        for x in (3, W - 5):
            post(g, x, 8, 2, 15, 2, "bark")
        g.box(5, 12, 8, W - 5, 14, 10, "wood.shade")
        house(g, 2, 14, 7, 4, 3, "cloth", "roof") if False else None
        house(g, 6, 14, 7, 4, 3, "flower_a", "cloth2")
        house(g, 14, 12, 7, 4, 3, "accent2", "roof")
        for x in (8, 12, 16):
            g.box(x, 10, 9, x + 1, 12, 10, "bark.light")
