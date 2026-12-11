"""Paint splat decals, 1 voxel thick on the ground (the game's paint motif, for stage floors and plaza):
A big splat with flung drops, B two-colour overlapped splat, C a splat with creature paw prints running through it.
10 x 10 studs. Colours follow the palette (flower_a, cloth, flower_b, accent)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_PaintSplat", "category": "prop", "tags": ["decor", "paint", "decal"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (20, 2, 20),
        "variants": {"A": {}, "B": {}, "C": {}}}


def paw(g, x, z, role):
    g.box(x, 0, z, x + 3, 1, z + 2, role)
    for dx in (-1, 0, 2, 3):
        g.set(x + dx, 0, z - 2 if dx in (0, 2) else z - 1, role)
    g.set(x + 1, 0, z - 2, None)


def build(g, ctx):
    v = variant(ctx)
    if v == "A":
        splat(g, 10, 10, 0, 7, "flower_a", seed=1, arms=7)
        m = g.is_("flower_a")
        g.paint(m & (noise.hash3(g.X, g.Y, g.Z, 7) > 0.84), "flower_a.light")
        g.paint(m & (noise.hash3(g.X, g.Y, g.Z, 9) > 0.9), "flower_a.shade")
        g.box(9, 1, 9, 11, 2, 11, "flower_a.light") if False else None
    elif v == "B":
        splat(g, 8, 11, 0, 6.5, "cloth", seed=2, arms=6)
        splat(g, 12, 9, 0, 5, "flower_b", seed=4, arms=5)
        splat(g, 11, 10, 1, 2.6, "flower_b.light", seed=6, arms=4) if False else None
        g.paint(g.is_("flower_b") & (noise.hash3(g.X, g.Y, g.Z, 3) > 0.85), "flower_b.light")
        g.paint(g.is_("cloth") & (noise.hash3(g.X, g.Y, g.Z, 5) > 0.88), "cloth.light")
    else:
        splat(g, 10, 10, 0, 7.5, "accent", seed=3, arms=6)
        paw(g, 5, 12, "flower_a")
        paw(g, 11, 9, "flower_a")
        paw(g, 14, 15, "flower_a") if False else None
        g.paint(g.is_("accent") & (noise.hash3(g.X, g.Y, g.Z, 2) > 0.86), "accent.light")
