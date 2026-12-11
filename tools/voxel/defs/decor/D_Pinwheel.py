"""Garden pinwheels on a stick, turned about 30 degrees so the blades face the three-quarter view: A four-blade pinwheel,
B big double-layer wheel, C twin pinwheels on a crooked stick. Short poles: 9 studs tall at most. Hub is gold.
The wheel plane is turned about 30 degrees (it steps toward -Z as X grows) so it faces the camera that looks from front-right (-Z, +X)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Pinwheel", "category": "prop", "tags": ["decor", "pinwheel", "windy"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"],
        "size": lambda p, t: (24, 19, 16) if p["variant"] == "C" else (16, 19, 16),
        "variants": {"A": {}, "B": {}, "C": {}}}


def head(g, cx, cz, cy, r, cols, off=(0, 0)):
    """Four wedge blades (rotated 90 degrees each) in the diagonal plane; each voxel is one diagonal step wide."""
    ox, oz = off
    for k in range(4):
        col = cols[k % len(cols)]
        for i in range(1, r + 1):
            for j in range(0, i):
                dx, dy = i, j
                for _ in range(k):
                    dx, dy = -dy, dx
                shade = col if j < i - 1 else col + ".shade"
                diag(g, cx + ox, cz + oz, dx, cy + dy, shade, 2)
    g.box(cx + ox - 1, cy - 1, cz + oz - 1, cx + ox + 1, cy + 1, cz + oz + 1, "gold")
    g.box(cx + ox, cy - 1, cz + oz - 2, cx + ox + 1, cy + 1, cz + oz - 1, "gold.light")


def build(g, ctx):
    v = variant(ctx)
    cx, cz = 8, 8
    g.chamfer_box(cx - 2, 0, cz - 2, cx + 2, 2, cz + 2, "soil", corner=1)
    if v == "A":
        post(g, cx - 1, cz - 1, 2, 12, 2, "bark")
        head(g, cx, cz, 13, 5, ["flower_a", "cloth", "cloth2", "flower_b"])
    elif v == "B":
        post(g, cx - 1, cz - 1, 2, 11, 2, "bark")
        head(g, cx, cz, 12, 6, ["flower_a", "trim", "cloth", "flower_b"])
        head(g, cx, cz, 12, 4, ["cloth", "accent", "trim", "flower_a"], off=(1, -1))
    else:
        cx, cz = 8, 8
        post(g, cx - 1, cz - 1, 2, 9, 2, "bark")
        post(g, cx + 6, cz - 1, 2, 12, 2, "bark.shade")
        g.box(cx - 1, 8, cz - 1, cx + 7, 9, cz + 1, "bark")
        head(g, cx, cz, 11, 4, ["flower_a", "cloth", "cloth2", "flower_b"])
        head(g, cx + 7, cz, 14, 4, ["cloth", "flower_b", "flower_a", "accent"])
