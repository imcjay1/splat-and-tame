"""Small footbridges over streams: A arched plank bridge with rope rails, B stone slab bridge with low walls,
C plain log bridge with a handrail. 4 studs wide, 8 or 12 long (along Z); deck is walkable (ground_y set).
Sits on the stream banks at deck height 1.5 studs."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_FootBridge", "category": "prop", "tags": ["decor", "bridge", "walkable", "solid"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 14, 32), "ground_y": 3,
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    W, H, D = g.shape
    if v == "A":
        # arched deck: height rises 3 -> 5 in the middle
        for z in range(D):
            t = (z - (D - 1) / 2) / (D / 2)
            top = 5 - int(round(2 * t * t * 1.0))
            top = max(3, top)
            g.box(2, top - 2, z, W - 2, top, z, None)
            g.box(2, top - 1, z, W - 2, top, z + 1, "wood")
        m = g.is_("wood")
        g.planks(m, ("wood", "wood.light", "wood.shade", "wood"), width=1, axis="z", seed=1)
        # stringers under
        for x in (2, W - 4):
            for z in range(D):
                t = (z - (D - 1) / 2) / (D / 2)
                top = max(3, 5 - int(round(2 * t * t)))
                g.box(x, top - 3, z, x + 2, top - 1, z + 1, "bark")
        # posts and rope rails
        for x in (1, W - 3):
            for z in (2, 10, 21, 29):
                t = (z - (D - 1) / 2) / (D / 2)
                top = max(3, 5 - int(round(2 * t * t)))
                g.box(x, top, z, x + 2, top + 6, z + 2, "bark")
                g.box(x, top + 6, z, x + 2, top + 7, z + 2, "bark.light")
            for z in range(2, 31):
                t = (z - (D - 1) / 2) / (D / 2)
                top = max(3, 5 - int(round(2 * t * t)))
                g.set(x, top + 3 + (1 if 8 < z < 24 else 0) * 0, z, "trim")
                g.set(x + 1, top + 3, z, "trim")
        # bank blocks at each end
        for z0 in (0, D - 3):
            g.box(0, 0, z0, W, 3, z0 + 3, "soil")
            g.box(0, 2, z0, W, 3, z0 + 3, "grass")
    elif v == "B":
        for z in range(D):
            g.box(1, 1, z, W - 1, 3, z + 1, "stone")
        g.box(0, 0, 0, W, 3, 4, "stone.shade") if False else None
        # slab deck with arch cut under the middle
        arch = (g.Z >= 8) & (g.Z < D - 8) & (g.X >= 4) & (g.X < W - 4) & (g.Y < 1 + 1 - 1 + 1)
        g.fill((g.Y == 0) & (g.Z >= 6) & (g.Z < D - 6) & (g.X >= 3) & (g.X < W - 3), None)
        for x in (1, W - 3):
            g.chamfer_box(x, 3, 0, x + 2, 6, D, "stone", corner=0)
            for z in (0, D - 3):
                g.chamfer_box(x - 1, 3, z, x + 3, 8, z + 3, "stone", corner=1)
        m = g.is_("stone")
        g.bricks(m, ("stone", "stone.light", "stone.shade"), length=3, height=1, seed=2)
        g.paint(m & (g.Y == 2) & (g.X > 1) & (g.X < W - 2), "stone.light")
        g.grass_cap("leaf", depth=1, drip=1, drip_chance=0.3, under=("stone", "stone.light", "stone.shade")) if False else None
        g.speckle(m & (g.Y >= 3), "leaf", 0.12, seed=4)
    else:
        # lantern bridge: plank deck on log stringers, rope sides, a glowing lantern post at each corner
        for x in (2, W - 4):
            d2 = (g.Y + .5 - 1.5) ** 2
            g.box(x, 0, 2, x + 2, 3, D - 2, "bark")
            g.paint(g.is_("bark") & (g.Y == 2), "bark.light")
            end = ((g.Z == 2) | (g.Z == D - 3)) & g.is_("bark")
            g.paint(end, "wood.light")
        for z in range(2, D - 2):
            g.box(4, 2, z, W - 4, 3, z + 1, "wood")
        g.planks(g.is_("wood") & (g.X >= 4) & (g.X < W - 4), ("wood", "wood.light", "wood", "wood.shade"), width=1, axis="z", seed=3)
        for x in (1, W - 3):
            for z in (2, D - 5):
                g.box(x, 3, z, x + 2, 12, z + 2, "bark")
                g.box(x - 1, 12, z - 1, x + 3, 13, z + 3, "metal")
                g.box(x, 13, z, x + 2, 16, z + 2, "glow")
                g.box(x - 1, 16, z - 1, x + 3, 17, z + 3, "metal")
            for z in range(4, D - 4):
                sag = int(round(2 * (1 - ((z - (D - 1) / 2) / (D / 2 - 4)) ** 2)))
                g.set(x, 9 - sag + 2, z, "trim")
                g.set(x + 1, 9 - sag + 2, z, "trim")
        g.box(0, 0, 0, W, 2, 2, "soil"); g.box(0, 0, D - 2, W, 2, D, "soil")
        g.box(0, 1, 0, W, 2, 2, "grass"); g.box(0, 1, D - 2, W, 2, D, "grass")
