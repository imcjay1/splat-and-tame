"""Scarecrows: A classic with a straw hat and patched coat, B jolly one with a pumpkin head and a scarf, C tiny
sack-headed scarecrow with a crow on its arm. Arms out along X. 8 studs wide, 14 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Scarecrow", "category": "prop", "tags": ["decor", "scarecrow", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (22, 36, 10),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 11
    z = 4
    g.box(c - 1, 0, z, c + 1, 26, z + 2, "bark")           # pole
    g.chamfer_box(c - 3, 0, z - 2, c + 3, 2, z + 4, "soil", corner=1)
    g.box(c - 9, 18, z, c + 9, 20, z + 2, "bark")           # arms beam
    # body: coat
    coat = "roof" if v == "A" else ("flower_b" if v == "B" else "cloth")
    g.chamfer_box(c - 4, 8, z - 1, c + 4, 20, z + 3, coat, corner=1)
    g.box(c - 9, 17, z - 0, c - 4, 21, z + 2, coat)
    g.box(c + 4, 17, z - 0, c + 9, 21, z + 2, coat)
    g.paint(g.is_(coat) & (g.Y == 8), coat + ".shade")
    g.paint(g.is_(coat) & (g.Y >= 19), coat + ".light")
    # straw hands and hem
    for x0 in (c - 11, c + 9):
        g.box(x0, 17, z, x0 + 2, 21, z + 2, "cloth.light") if False else None
        g.box(x0, 18, z - 1, x0 + 2, 20, z + 3, "path")
    for x in range(c - 3, c + 3, 2):
        g.box(x, 5, z, x + 1, 8, z + 2, "path")
    # patch and buttons on the coat front (-Z)
    g.box(c - 3, 11, z - 2, c, 14, z - 1, "flower_a") if v != "B" else None
    g.box(c - 3, 11, z - 1, c, 14, z, "flower_a") if v == "A" else None
    g.set(c + 1, 16, z - 2, "gold") if False else None
    g.box(c + 1, 16, z - 2, c + 2, 17, z - 1, "gold")
    g.box(c + 1, 13, z - 2, c + 2, 14, z - 1, "gold")
    if v == "A":
        g.chamfer_box(c - 3, 21, z - 2, c + 3, 27, z + 4, "path", corner=1)       # straw head
        g.box(c - 2, 24, z - 3, c - 1, 25, z - 2, "ink"); g.box(c + 1, 24, z - 3, c + 2, 25, z - 2, "ink")
        g.box(c - 1, 22, z - 3, c + 1, 23, z - 2, "roof.shade")
        g.chamfer_box(c - 6, 27, z - 5, c + 6, 28, z + 7, "path.shade", corner=2)   # hat brim
        g.chamfer_box(c - 3, 28, z - 2, c + 3, 33, z + 4, "path.shade", corner=1)
        g.box(c - 3, 28, z - 2, c + 3, 29, z + 4, "flower_a")
        g.set(c + 3, 29, z - 2, "flower_a") if False else None
    elif v == "B":
        g.chamfer_box(c - 4, 21, z - 3, c + 4, 29, z + 5, "roof", corner=2, top=1, bottom=1)   # pumpkin head
        stripes(g, g.is_any("roof", "roof.light", "roof.shade") & (g.Y >= 21), ["roof", "roof.shade"], 2, "x")
        g.box(c - 3, 25, z - 3, c - 1, 27, z - 2, "glow"); g.box(c + 1, 25, z - 3, c + 3, 27, z - 2, "glow")
        g.box(c - 2, 22, z - 3, c + 2, 24, z - 2, "glow")
        g.set(c - 1, 23, z - 3, "roof") if False else None
        g.box(c - 1, 29, z, c + 1, 31, z + 2, "leaf")
        g.box(c - 5, 19, z - 2, c + 5, 21, z + 4, "cloth")   # scarf
        stripes(g, g.is_("cloth") & (g.Y >= 19), ["cloth", "flower_a"], 2, "x")
        g.box(c + 3, 13, z - 2, c + 5, 20, z - 1, "cloth")
        g.box(c - 5, 26, z + 3, c + 5, 27, z + 7, "path.shade") if False else None
    else:
        g.chamfer_box(c - 3, 21, z - 2, c + 3, 28, z + 4, "path.light", corner=1)  # sack head
        g.box(c - 2, 28, z - 1, c + 2, 30, z + 3, "path.light")
        g.box(c - 1, 30, z, c + 1, 32, z + 2, "path.light")
        g.box(c - 3, 21, z - 2, c + 3, 22, z + 4, "bark")   # string tie
        g.box(c - 2, 24, z - 3, c - 1, 25, z - 2, "ink"); g.box(c + 1, 24, z - 3, c + 2, 25, z - 2, "ink")
        g.box(c - 1, 22, z - 3, c + 1, 23, z - 2, "ink") if False else None
        for x in (c - 2, c, c + 2):
            g.set(x, 23, z - 3, "ink")
        # crow on the right arm
        g.ellipsoid(c + 7, 24, z + 1, 2.4, 2.2, 2.2, "ink")
        g.box(c + 5, 23, z - 1, c + 6, 24, z, "gold")
        g.set(c + 6, 25, z - 1, "trim"); g.box(c + 8, 21, z, c + 11, 22, z + 2, "ink")
        g.set(c + 7, 21, z + 1, "gold") if False else None
        g.box(c + 7, 20, z, c + 8, 21, z + 1, "gold") if False else None
