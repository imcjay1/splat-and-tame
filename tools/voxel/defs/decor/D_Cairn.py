"""Cairns: stacked balancing stones, each a distinct flat-bottomed pebble. A five stones graded large to small with
moss on the top two and pebbles at the base, B three stones topped with a little flag, C four stones with a glowing
rune on the second (Neon). 6 to 8 studs wide, up to 11 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Cairn", "category": "prop", "tags": ["decor", "cairn", "solid"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (16, 26, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}

ROLES = ["rock", "rock.light", "rock.shade", "rock.light", "rock"]


def pebble(g, cx, cz, y0, w, d, h, role, corner=1):
    g.ellipsoid(cx, y0 + h / 2, cz, w / 2, h / 2 + 0.35, d / 2, role)


def build(g, ctx):
    v = variant(ctx)
    c = 8
    if v == "A":
        spec = ((14, 12, 4, 0, 0), (11, 10, 4, 1, -1), (9, 8, 4, -1, 0), (6, 6, 3, 1, 1), (4, 4, 3, 0, 0))
    elif v == "B":
        spec = ((14, 12, 5, 0, 0), (10, 9, 4, -1, 1), (7, 6, 4, 1, 0))
    else:
        spec = ((14, 13, 5, 0, 0), (11, 9, 5, -1, 0), (8, 8, 4, 1, 1), (5, 5, 3, 0, -1))
    y = 0
    tops = []
    for i, (w, d, h, ox, oz) in enumerate(spec):
        pebble(g, c + ox, c + oz, y, w, d, h, ROLES[i], corner=2 if w > 6 else 1)
        tops.append((y, h, c + ox, c + oz, w, d))
        y += h - 1
    for (y0, h, cx, cz, w, d), r in zip(tops, ROLES):
        pass
    m = g.solid
    tone(g, top_layer(m) & m, "light")
    tone(g, bottom_layer(m) & m & (g.Y < 3), "shade")
    # pebbles and tufts at the base
    if v == "A":
        pebble(g, 2, 13, 0, 4, 4, 2, "stone", 1)
        pebble(g, 14, 3, 0, 4, 3, 2, "rock", 1)
        g.fill(top_layer(g.solid) & (g.Y >= y - 3) & (g.Y < y + 1) & (noise.hash3(g.X, g.Y, g.Z, 5) < 0.6) & (g.X >= 5) & (g.X <= 10), "leaf")
        tuft(g, 12, 0, 12, 2); tuft(g, 3, 0, 4, 2, "leaf.light")
    elif v == "B":
        top = y
        g.box(c + 1, top, c, c + 2, top + 9, c + 1, "bark")
        g.box(c + 2, top + 5, c, c + 7, top + 9, c + 1, "flower_a")
        g.box(c + 7, top + 6, c, c + 8, top + 8, c + 1, "flower_a")
        g.paint(g.is_("flower_a") & (g.Y == top + 8), "flower_a.light")
        tuft(g, 3, 0, 12, 2); tuft(g, 13, 0, 3, 2, "leaf.light")
    else:
        y0, h, cx, cz, w, d = tops[1]
        zf = min(z for z in range(g.D) if g.solid[cx, y0 + 2, z])
        for dx, dy in ((0, 0), (0, 1), (0, 2), (-1, 1), (1, 1), (0, 3)):
            g.set(cx + dx, y0 + dy, zf, "glow")
        tuft(g, 13, 0, 12, 2)
