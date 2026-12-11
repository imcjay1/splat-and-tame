"""Shepherd's-crook lantern posts: A one lantern, B two lanterns on a crossbar, C a tall crook with a chunky
brass lantern. Lamp glass is a separate Neon part. 4 x 4 studs, 8 to 12 studs tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_LanternCrook", "category": "prop", "tags": ["decor", "lantern", "light"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
        "size": lambda p, t: (16, 24, 8) if p["variant"] == "B" else (12, 24, 8),
        "variants": {"A": {}, "B": {}, "C": {}}}


def lantern(g, x, ytop, z, size=3):
    """Hanging lantern: chain link, cap, glowing glass, base. (x, z) = centre column; ytop = hook point."""
    g.set(x, ytop - 1, z, "metal")
    g.box(x - 1, ytop - 2, z - 1, x + 2, ytop - 1, z + 2, "metal")
    g.box(x - 1, ytop - 2 - size, z - 1, x + 2, ytop - 2, z + 2, "glow")
    for cx_, cz_ in ((x - 1, z - 1), (x + 1, z - 1), (x - 1, z + 1), (x + 1, z + 1)):
        g.box(cx_, ytop - 2 - size, cz_, cx_ + 1, ytop - 2, cz_ + 1, "metal")
    g.box(x - 1, ytop - 3 - size, z - 1, x + 2, ytop - 2 - size, z + 2, "metal.shade")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    # stone footing
    g.chamfer_box(cx - 3, 0, cz - 3, cx + 3, 2, cz + 3, "stone", corner=1)
    g.bricks(g.is_("stone"), ("stone", "stone.light", "stone.shade"), 2, 1)
    if v == "A":
        post(g, cx - 1, cz - 1, 2, 19, 2, "bark")
        g.box(cx - 1, 19, cz - 1, cx + 5, 21, cz + 1, "bark")      # arm
        g.box(cx + 4, 18, cz - 1, cx + 5, 19, cz + 1, "bark")      # drop
        g.box(cx + 1, 17, cz - 1, cx + 2, 19, cz, "bark")
        lantern(g, cx + 4, 19, cz - 1 + 0, 3) if False else None
        lantern(g, cx + 4, 19, cz, 3)
    elif v == "B":
        post(g, cx - 1, cz - 1, 2, 19, 2, "bark")
        g.box(cx - 7, 19, cz - 1, cx + 7, 21, cz + 1, "bark")
        for s in (-1, 1):
            g.box(cx + s * 3 - (1 if s < 0 else 0), 17, cz - 1, cx + s * 3 + (1 if s > 0 else 0), 19, cz + 1, "bark.light")
        lantern(g, cx - 6, 19, cz - 0, 3)
        lantern(g, cx + 5, 19, cz - 0, 3)
        g.box(cx - 2, 15, cz - 1, cx + 2, 16, cz + 1, "cloth")  # ribbon tie
    else:
        post(g, cx - 1, cz - 1, 2, 22, 2, "metal")
        g.box(cx - 2, 21, cz - 1, cx + 5, 23, cz + 1, "metal")
        g.set(cx + 4, 20, cz, "metal")
        g.box(cx + 2, 19, cz - 1, cx + 3, 21, cz, "gold")
        lantern(g, cx + 4, 20, cz, 4)
        g.paint(g.is_("metal") & (g.Y > 18), "gold")
