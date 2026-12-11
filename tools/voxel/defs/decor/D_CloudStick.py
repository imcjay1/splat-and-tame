"""Cloud puffs on sticks: A a single fluffy cloud on a wooden stick in a soil mound, B a cloud with a little rainbow
arching out of it, C a small rain cloud with falling drops (Glass parts). Cheerful sky-stage markers.
10 studs wide, 16 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_CloudStick", "category": "prop", "tags": ["decor", "sky", "cloud"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (24, 36, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 7
    cx = 12
    g.chamfer_box(cx - 4, 0, c - 4, cx + 4, 3, c + 4, "soil", corner=2)
    g.fill(top_layer(g.solid) & (noise.hash3(g.X, g.Y, g.Z, 3) < 0.7), "grass")
    g.box(cx - 1, 3, c - 1, cx + 1, 22, c + 1, "bark")
    g.paint(g.is_("bark") & (g.Y % 5 == 0), "bark.shade")
    if v == "A":
        cloud(g, cx, 27, c, 7)
        g.set(cx - 3, 28, c - 5, "trim") if False else None
    elif v == "B":
        cloud(g, cx - 3, 26, c, 6.5)
        cols = ["flower_a", "cloth", "leaf", "flower_b", "roof"]
        # rainbow: half ring in the XY plane at the front of the cloud, ending in the ground side
        for ring, col in zip(range(5), ("flower_a", "cloth", "leaf", "flower_b")):
            r0 = 7 + ring
            for x in range(g.W):
                for y in range(g.H):
                    d = (x + .5 - (cx + 1)) ** 2 + (y + .5 - 25) ** 2
                    if (r0 - 1) ** 2 < d <= r0 ** 2 and y >= 25 and (g.Z[0, 0, c - 6] == c - 6):
                        g.set(x, y, c - 5 + ring % 1, col) if False else None
                        g.set(x, y, c - 5, col)
        tone(g, g.is_any("flower_a", "cloth", "leaf", "flower_b") & (g.Z == c - 5) & (g.Y > 30), "light") if False else None
    else:
        cloud(g, cx, 27, c, 7, "metal")
        tone(g, g.is_("rock"), "light") if False else None
        
        for x, y, ln in ((cx - 5, 18, 5), (cx - 1, 16, 4), (cx + 3, 19, 5), (cx + 5, 15, 3), (cx - 3, 12, 3), (cx + 1, 11, 3)):
            g.box(x, y - 0, c - 1, x + 1, y + ln - 1, c, "water")
