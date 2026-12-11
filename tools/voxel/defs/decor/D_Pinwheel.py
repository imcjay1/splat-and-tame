"""Garden pinwheels on a stick: A four-blade pinwheel, B big eight-blade wheel, C twin pinwheels on a crooked
stick. Blades face front (-Z). Hub is gold. About 8 to 10 studs tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Pinwheel", "category": "prop", "tags": ["decor", "pinwheel", "windy"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"],
        "size": lambda p, t: (24, 34, 8) if p["variant"] == "C" else (16, 34, 8),
        "variants": {"A": {}, "B": {}, "C": {}}}

CYC = ["flower_a", "cloth", "roof", "flower_b"]


def wheel_head(g, cx, cy, z, r, blades=4, cols=CYC):
    for k in range(blades):
        col = cols[k % len(cols)]
        for i in range(1, r + 1):
            for j in range(0, i):
                dx, dy = i, j
                for _ in range(k % 4):
                    dx, dy = -dy, dx
                if blades == 8 and k >= 4:
                    dx, dy = dy, dx  # offset eight-blade pattern: mirrored wedges
                x, y = cx + dx, cy + dy
                g.set(x, y, z, col if (i + j) % 3 else col + ".light")
    g.box(cx - 1, cy - 1, z, cx + 1, cy + 1, z + 2, "gold")
    g.set(cx, cy, z + 2, "gold.light")


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    cx = W // 2
    g.chamfer_box(cx - 2, 0, 2, cx + 2, 2, 6, "soil", corner=1)
    g.box(cx - 1, 2, 3, cx + 1, 2, 5, "grass") if False else None
    if v == "A":
        post(g, cx - 1, 3, 2, 22, 2, "bark")
        wheel_head(g, cx, 24, 2, 6)
    elif v == "B":
        post(g, cx - 1, 3, 2, 20, 2, "bark")
        wheel_head(g, cx, 25, 2, 7, 4, ["flower_a", "trim", "cloth", "flower_b"])
        wheel_head(g, cx, 25, 3, 5, 4, ["cloth", "roof", "trim", "flower_a"])
    else:
        post(g, cx - 1, 3, 2, 16, 2, "bark")
        g.box(cx - 1, 16, 3, cx + 5, 18, 5, "bark") if False else None
        post(g, cx + 3, 3, 8, 20, 2, "bark.shade")
        g.box(cx - 1, 15, 3, cx + 5, 16, 5, "bark")
        wheel_head(g, cx, 21, 2, 4, 4, ["flower_a", "cloth", "roof", "flower_b"])
        wheel_head(g, cx + 5, 27, 2, 5, 4, ["cloth", "flower_b", "flower_a", "roof"]) if False else None
        wheel_head(g, cx + 5, 26, 2, 5, 4, ["cloth", "flower_b", "flower_a", "roof"])
