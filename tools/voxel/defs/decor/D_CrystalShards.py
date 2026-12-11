"""Crystal shard clusters for the hub (and any island): A a fan of five shards on a rock, B one tall obelisk crystal
with a glowing band on a stepped stone base, C two leaning crystals with small shards hovering above. Crystal colour is
the palette accent; the glowing cores are Neon parts. 5 to 7 studs wide, 6 to 13 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_CrystalShards", "category": "prop", "tags": ["decor", "crystal", "glow", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 30, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def core(g, cx, cz, y0, y1, w=1):
    g.box(cx, y0, cz, cx + w, y1, cz + w, "glow")


def build(g, ctx):
    v = variant(ctx)
    c = 8
    K = {"A": "accent", "B": "flower_a", "C": "flower_b"}[v]
    g.chamfer_box(c - 6, 0, c - 6, c + 6, 3, c + 6, "rock", corner=3)
    g.chamfer_box(c - 4, 3, c - 4, c + 4, 4, c + 4, "rock", corner=2)
    if v == "A":
        for (x, z, w, h, tx, tz) in ((c, c, 6, 22, 0, 0), (c - 4, c - 1, 4, 14, -2, 0), (c + 4, c - 1, 4, 16, 2, 1),
                                     (c - 1, c + 4, 4, 11, 0, 2), (c + 1, c - 4, 3, 9, 1, -1)):
            crystal(g, x, z, 3, w, h, tx, tz, K)
        core(g, c, c, 6, 15, 2)
        core(g, c + 4, c - 1, 6, 11) if False else None
    elif v == "B":
        g.chamfer_box(c - 5, 4, c - 5, c + 5, 6, c + 5, "stone", corner=2)
        crystal(g, c, c, 6, 6, 24, 0, 0, K)
        g.box(c - 3, 14, c - 3, c + 3, 16, c + 3, K + ".light") if False else None
        # glowing band on all four faces
        for (x, z) in ((c - 3, c - 3),):
            pass
        band = g.is_any(K) & (g.Y >= 13) & (g.Y < 15)
        g.fill(band & ((g.X == c - 3) | (g.X == c + 2) | (g.Z == c - 3) | (g.Z == c + 2)), "glow")
        g.fill(g.is_("glow") & (g.Y >= 13) & (g.Y < 15) & (((g.X == c - 3) | (g.X == c + 2)) & ((g.Z == c - 3) | (g.Z == c + 2))), K)
        g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 3, 1)
    else:
        crystal(g, c - 3, c, 3, 6, 18, -2, 0, K)
        crystal(g, c + 3, c + 1, 3, 5, 13, 2, 1, K)
        core(g, c - 3, c, 5, 14)
        for (x, y, z, w, h) in ((c - 1, 26, c - 2, 2, 4), (c + 5, 22, c + 3, 2, 3), (c - 6, 24, c + 3, 2, 3)):
            crystal(g, x, z, y, w, h, 0, 0, K) if False else None
            g.box(x, y, z, x + w, y + h - 1, z + w, K)
            g.box(x, y + h - 1, z, x + w - 1, y + h, z + w - 1, K + ".light")
    m = g.is_(K)
    tone(g, m & ((g.X + g.Z) % 4 == 0) & (g.Y > 8), "light")
    g.paint(g.is_("rock") & (g.Y == 3), "rock.light")
    tuft(g, 2, 0, 2, 2) if False else None
