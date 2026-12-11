"""Tiny bridge rail kit, 16 studs per Run (32 x 4 voxels), chainable like FenceSegment: A Run = post at the left end plus
a double rail to the right edge, B Post = the closing end post (4 x 4), C Run with flower boxes hung on the rail. Rails sit
at hand height (6 studs) to flank a FootBridge deck; rotate 90 degrees for runs along Z."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *
ISL = ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"]

META = {"name": "D_RailKit", "category": "fence", "tags": ["decor", "rail", "bridge", "boundary"], "island": "any",
        "islands": ISL, "size": lambda p, t: (4, 14, 4) if p["variant"] == "B" else (32, 14, 4),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    post(g, 0, 0, 0, 13, 4 if v == "B" else 4, "bark")
    g.box(0, 12, 0, 4, 14, 4, "bark.light")
    g.set(1, 14, 1, "gold") if False else None
    if v == "B":
        return
    for y0 in (4, 9):
        wood_box(g, 4, y0, 1, W, y0 + 2, 3, "wood", axis="x", width=2, seed=y0)
    for x in range(12, W - 3, 8):
        g.box(x, 0, 1, x + 2, 11, 3, "bark.shade")                # mid balusters
    if v == "C":
        for x in (8, 22):
            g.box(x, 3, 0, x + 6, 8, 1, "wood.shade") if False else None
            wood_box(g, x, 3, 0, x + 6, 8, 4, "roof", axis="x", width=2, seed=x)
            g.box(x + 1, 7, 1, x + 5, 8, 3, "soil")
            for i, c in enumerate(("flower_a", "cloth", "cloth2")):
                flower(g, x + 1 + i * 2, 8, 1, 3 + i % 2, c) if False else (g.box(x + 1 + i * 2, 8, 1, x + 3 + i * 2, 11 + i % 2, 3, c), g.set(x + 2 + i * 2, 11 + i % 2, 2, "gold"))
