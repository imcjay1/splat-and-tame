"""Paint-splattered fence, one 16 stud segment along X (32 x 4 voxels), post at the left end, pickets reach the right
edge so runs chain like FenceSegment (anchors 16 studs apart). A white pickets with colour splats, B rainbow pickets,
C pickets with a paint bucket at the foot and long drips. Rotate 90 degrees for runs along Z."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_PaintFence", "category": "fence", "tags": ["decor", "fence", "paint", "boundary"], "island": "any",
        "islands": ISL, "size": (32, 13, 4), "variants": {"A": {}, "B": {}, "C": {}}}

RAINBOW = ["flower_a", "roof", "gold", "leaf", "accent2", "cloth", "cloth2"]


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    post(g, 0, 1, 0, 13, 3, "bark")
    g.box(0, 12, 1, 3, 13, 4, "bark.light")
    for y0 in (3, 7):  # rails
        g.box(3, y0, 2, W, y0 + 2, 4, "wood.shade")
    for i, x in enumerate(range(5, W - 1, 4)):
        if v == "C" and i == 2:
            continue
        top = 10 if i % 2 == 0 else 11
        col = "trim" if v != "B" else RAINBOW[i % len(RAINBOW)]
        g.box(x, 0, 0, x + 3, top, 2, col)
        g.box(x, top, 0, x + 3, top + 1, 2, col + ".light")
        g.set(x + 1, top + 1, 0, col + ".light"); g.set(x + 1, top + 1, 1, col + ".light")
    if v == "A":
        for x, y, c in ((6, 7, "flower_a"), (14, 5, "cloth"), (22, 8, "accent2"), (28, 4, "cloth2")):
            g.box(x, y, 0, x + 3, y + 3, 1, c); g.box(x + 1, y + 3, 0, x + 2, y + 5, 1, c)
            g.set(x - 1, y + 1, 0, c)
    elif v == "C":
        for x, c, ln in ((9, "flower_a", 5), (17, "cloth", 7), (25, "accent2", 4)):
            g.box(x, 10 - ln + 3, 0, x + 2, 11, 1, c)
            g.box(x - 1, 9, 0, x + 3, 11, 1, c)
        paint_tin(g, 14, 2, 0, 4, 2, "flower_a")
