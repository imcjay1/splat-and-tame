"""Garden gnomes: A classic red-hat gnome with a white beard and a lantern, B gnome with a flower-crown hat and a
watering can, C sleepy gnome sitting on a toadstool. 4 studs wide, 8 to 11 tall (cone hat included)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Gnome", "category": "prop", "tags": ["decor", "gnome", "solid"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (16, 26, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def gnome(g, cx, cz, y0, hat, coat):
    # boots, coat with belt, arms, head, beard, nose, straight cone hat with a wide brim
    g.box(cx - 3, y0, cz - 2, cx, y0 + 2, cz + 2, "bark")
    g.box(cx, y0, cz - 2, cx + 3, y0 + 2, cz + 2, "bark")
    g.chamfer_box(cx - 3, y0 + 2, cz - 3, cx + 3, y0 + 9, cz + 3, coat, corner=1, top=1)
    g.box(cx - 3, y0 + 5, cz - 3, cx + 3, y0 + 6, cz + 3, "bark")
    g.box(cx - 1, y0 + 5, cz - 3, cx + 1, y0 + 6, cz - 2, "gold")
    g.box(cx - 4, y0 + 4, cz - 1, cx - 3, y0 + 8, cz + 2, coat)
    g.box(cx + 3, y0 + 4, cz - 1, cx + 4, y0 + 8, cz + 2, coat)
    g.box(cx - 4, y0 + 3, cz - 1, cx - 3, y0 + 4, cz + 2, "flower_a.light")
    g.box(cx + 3, y0 + 3, cz - 1, cx + 4, y0 + 4, cz + 2, "flower_a.light")
    g.ellipsoid(cx, y0 + 11, cz, 3, 2.6, 3, "flower_a.light")            # head
    g.chamfer_box(cx - 3, y0 + 7, cz - 4, cx + 3, y0 + 11, cz - 2, "trim", corner=1)   # beard
    g.box(cx - 1, y0 + 6, cz - 4, cx + 1, y0 + 7, cz - 3, "trim")
    g.box(cx - 1, y0 + 10, cz - 5, cx + 1, y0 + 12, cz - 3, "flower_a")  # nose
    g.set(cx - 2, y0 + 12, cz - 3, "ink"); g.set(cx + 1, y0 + 12, cz - 3, "ink")
    g.chamfer_box(cx - 5, y0 + 13, cz - 5, cx + 5, y0 + 14, cz + 5, hat, corner=2)   # brim
    for i, r in enumerate((4, 4, 3, 3, 3, 2, 2, 2, 1, 1)):
        ox = 0 if i < 7 else 1
        g.chamfer_box(cx - r + ox, y0 + 14 + i, cz - r, cx + r + ox, y0 + 15 + i, cz + r, hat, corner=1 if r > 2 else 0)
    g.paint(g.is_(hat) & (g.Y == y0 + 13), hat + ".shade")
    tone(g, g.is_(hat) & (g.Y >= y0 + 16) & (g.X < cx), "light")


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 6
    if v == "A":
        gnome(g, cx, cz, 0, "roof", "cloth2")
        g.box(cx + 4, 6, cz - 3, cx + 5, 8, cz - 2, "bark")            # lantern held out in front
        g.box(cx + 3, 3, cz - 4, cx + 6, 6, cz - 1, "glow")
        g.box(cx + 3, 6, cz - 4, cx + 6, 7, cz - 1, "metal")
        g.box(cx + 3, 2, cz - 4, cx + 6, 3, cz - 1, "metal")
    elif v == "B":
        gnome(g, cx, cz, 0, "flower_a", "leaf")
        for x in range(cx - 4, cx + 4, 2):                              # flower crown on the brim
            g.box(x, 14, cz - 5, x + 1, 16, cz - 4, ("cloth", "flower_a", "cloth2")[(x // 2) % 3])
        g.box(cx + 4, 0, cz - 3, cx + 8, 4, cz + 1, "metal")           # watering can
        g.box(cx + 4, 4, cz - 3, cx + 8, 5, cz + 1, "metal.light")
        g.box(cx + 8, 2, cz - 2, cx + 11, 3, cz - 1, "metal"); g.box(cx + 10, 3, cz - 2, cx + 11, 5, cz - 1, "metal")
    else:
        g.box(cx - 2, 0, cz - 2, cx + 2, 3, cz + 2, "trim")
        g.chamfer_box(cx - 5, 3, cz - 5, cx + 5, 6, cz + 5, "roof", corner=2, top=1)
        g.set(cx - 3, 5, cz - 4, "trim"); g.set(cx + 2, 5, cz - 3, "trim"); g.set(cx + 3, 5, cz + 1, "trim")
        gnome(g, cx, cz, 6, "accent2", "cloth")
