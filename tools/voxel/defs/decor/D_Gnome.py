"""Garden gnomes: A classic red-hat gnome with a white beard and a lantern, B gnome in a flower-crown hat with a
watering can, C sleepy gnome sitting on a toadstool. 4 to 5 studs wide, 8 to 12 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Gnome", "category": "prop", "tags": ["decor", "gnome", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 28, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def gnome(g, cx, cz, y0, hat, coat="flower_b", seat=False):
    # boots, body, belt, beard, nose, hat cone
    g.box(cx - 3, y0, cz - 2, cx - 0, y0 + 2, cz + 2, "bark")
    g.box(cx, y0, cz - 2, cx + 3, y0 + 2, cz + 2, "bark")
    g.chamfer_box(cx - 3, y0 + 2, cz - 3, cx + 3, y0 + 9, cz + 3, coat, corner=1, top=1)
    g.box(cx - 3, y0 + 5, cz - 3, cx + 3, y0 + 6, cz + 3, "bark")        # belt
    g.set(cx, y0 + 5, cz - 3, "gold"); g.set(cx - 1, y0 + 5, cz - 3, "gold")
    g.box(cx - 3, y0 + 3, cz - 3, cx - 2, y0 + 7, cz - 2, coat) if False else None
    # beard (front) and face
    g.chamfer_box(cx - 3, y0 + 7, cz - 4, cx + 3, y0 + 11, cz - 2, "trim", corner=1)
    g.box(cx - 1, y0 + 8, cz - 5, cx + 1, y0 + 10, cz - 4, "roof.light") if False else None
    g.box(cx - 1, y0 + 9, cz - 5, cx + 1, y0 + 11, cz - 4, "flower_a")  # nose
    g.chamfer_box(cx - 3, y0 + 9, cz - 3, cx + 3, y0 + 13, cz + 3, "path.light", corner=1) if False else None
    g.chamfer_box(cx - 3, y0 + 10, cz - 2, cx + 3, y0 + 13, cz + 3, "path", corner=1)
    g.set(cx - 2, y0 + 12, cz - 3, "ink") if False else None
    # hat: stepped cone leaning back
    for i in range(10):
        r = max(1, 4 - i * 4 // 9)
        ox = 0 if i < 6 else (i - 5) // 2
        g.chamfer_box(cx - r + ox, y0 + 13 + i, cz - r + 1 + (i // 4), cx + r + ox, y0 + 14 + i, cz + r + 1 + (i // 4), hat, corner=1 if r > 2 else 0)
    g.paint(g.is_(hat) & (g.Y == y0 + 13), hat + ".shade")
    g.box(cx - 4, y0 + 13, cz - 3, cx + 4, y0 + 14, cz + 4, hat)
    g.paint(g.is_(hat) & (g.Y == y0 + 13), hat + ".shade")
    tone(g, g.is_(hat) & (g.Y > y0 + 16), "light")


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 6
    if v == "A":
        g.chamfer_box(cx - 5, 0, cz - 5, cx + 5, 2, cz + 5, "grass", corner=2) if False else None
        gnome(g, cx, cz, 0, "roof", "flower_b")
        g.box(cx + 4, 7, cz - 3, cx + 5, 12, cz - 2, "bark") if False else None
        # lantern in the right hand
        g.box(cx + 3, 5, cz - 4, cx + 4, 8, cz - 3, "bark")
        g.box(cx + 3, 3, cz - 5, cx + 6, 5, cz - 2, "glow")
        g.box(cx + 3, 5, cz - 5, cx + 6, 6, cz - 2, "metal")
        g.box(cx + 3, 2, cz - 5, cx + 6, 3, cz - 2, "metal")
    elif v == "B":
        gnome(g, cx, cz, 0, "flower_a", "leaf")
        # flower crown on the hat brim
        for x in range(cx - 4, cx + 4, 2):
            g.set(x, 14, cz - 3, ("cloth", "flower_b")[(x // 2) % 2])
        # watering can at the feet
        g.box(cx + 4, 0, cz - 3, cx + 8, 4, cz + 1, "metal")
        g.box(cx + 4, 4, cz - 3, cx + 8, 5, cz + 1, "metal.light")
        g.box(cx + 8, 2, cz - 2, cx + 11, 3, cz - 1, "metal"); g.box(cx + 10, 3, cz - 2, cx + 11, 5, cz - 1, "metal")
        g.box(cx + 4, 5, cz - 2, cx + 5, 7, cz, "metal.shade") if False else None
    else:
        # toadstool seat
        g.box(cx - 2, 0, cz - 2, cx + 2, 4, cz + 2, "trim")
        g.chamfer_box(cx - 5, 4, cz - 5, cx + 5, 8, cz + 5, "roof", corner=2, top=1)
        g.set(cx - 3, 7, cz - 4, "trim"); g.set(cx + 2, 7, cz - 3, "trim"); g.set(cx, 7, cz + 3, "trim") if False else None
        g.set(cx + 3, 7, cz + 1, "trim")
        gnome(g, cx, cz, 8, "flower_b", "roof")
        g.set(cx - 2, 20, cz - 3, "ink") if False else None
