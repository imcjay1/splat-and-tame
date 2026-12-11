"""Balloon clusters tied down: A three balloons tied to a sandbag, B five bigger balloons tied to a stone, C a
balloon bunch lifting a wrapped gift box with a bow. Colours follow the palette. 6 studs wide, 17 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_BalloonCluster", "category": "prop", "tags": ["decor", "balloons", "party"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (24, 44, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}

COLS = ["flower_a", "cloth", "roof", "flower_b", "accent", "leaf"]


def balloon(g, cx, cy, cz, rx, ry, col):
    g.ellipsoid(cx, cy, cz, rx, ry, rx, col)
    g.box(int(cx) - 1, int(cy - ry) - 1, int(cz) - 1, int(cx) + 1, int(cy - ry), int(cz) + 1, col + ".shade")  # knot
    g.set(int(cx) - 1, int(cy + ry * 0.4), int(cz - rx) , col + ".light")
    g.set(int(cx) - 1, int(cy + ry * 0.4) + 1, int(cz - rx), "trim")


def string(g, x0, y0, z0, x1, y1, z1):
    n = max(abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))
    for i in range(n + 1):
        t = i / max(1, n)
        g.set(int(round(x0 + (x1 - x0) * t)), int(round(y0 + (y1 - y0) * t)), int(round(z0 + (z1 - z0) * t)), "trim")


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 12, 8
    if v == "A":
        g.chamfer_box(cx - 4, 0, cz - 3, cx + 4, 6, cz + 3, "cloth", corner=1, top=1)
        g.box(cx - 2, 6, cz - 1, cx + 2, 7, cz + 1, "bark")
        tone(g, g.is_("cloth") & (g.Y == 0), "shade")
        tops = ((cx - 6, 29, cz - 1, 4, 5, COLS[0]), (cx + 5, 31, cz + 1, 4, 5, COLS[1]), (cx, 36, cz - 1, 4, 5, COLS[2]))
        base = (cx, 7, cz)
    elif v == "B":
        g.chamfer_box(cx - 4, 0, cz - 4, cx + 4, 5, cz + 4, "rock", corner=2)
        g.box(cx - 1, 5, cz - 1, cx + 1, 7, cz + 1, "bark")
        tops = ((cx - 7, 27, cz, 4, 5, COLS[0]), (cx + 7, 28, cz, 4, 5, COLS[1]), (cx - 3, 34, cz + 2, 4.4, 5.4, COLS[2]),
                (cx + 3, 35, cz - 2, 4.4, 5.4, COLS[3]), (cx, 28, cz + 4, 3.6, 4.6, COLS[4]))
        base = (cx, 7, cz)
    else:
        crate(g, cx - 5, 0, cz - 5, 10, 8, "cloth")
        g.box(cx - 5, 3, cz - 5, cx + 5, 5, cz + 5, "flower_a") if False else None
        # ribbon cross + bow
        g.paint(g.is_("cloth") & (((g.X == cx - 1) | (g.X == cx)) | ((g.Z == cz - 1) | (g.Z == cz))), "flower_a")
        g.box(cx - 2, 8, cz - 1, cx + 2, 9, cz + 1, "flower_a")
        g.box(cx - 3, 9, cz - 1, cx - 1, 10, cz + 1, "flower_a"); g.box(cx + 1, 9, cz - 1, cx + 3, 10, cz + 1, "flower_a")
        tops = ((cx - 5, 28, cz, 4, 5, COLS[1]), (cx + 5, 29, cz, 4, 5, COLS[3]), (cx, 34, cz, 4.4, 5.4, COLS[2]),
                (cx - 1, 26, cz + 3, 3.6, 4.6, COLS[4]))
        base = (cx, 9, cz)
    for (x, y, z, rx, ry, col) in tops:
        string(g, base[0], base[1], base[2], int(x), int(y - ry) - 1, int(z))
    for (x, y, z, rx, ry, col) in tops:
        balloon(g, x, y, z, rx, ry, col)
