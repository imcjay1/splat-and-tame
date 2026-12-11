"""Slate terrace: walkable stepped slate slab, three 1 stud treads rising 4 studs with moss lips and a lightning scar.
About 16 x 16 x 4 studs. Variants A stairs, B corner, C wide. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_SlateTerrace", "category": "tile", "tags": ["tile", "walkable", "storm"], "island": "storm",
    "islands": ["storm"], "size": (32, 12, 32), "budget": 1500, "ground_y": 12,
    "variants": {"A": {"k": 0}, "B": {"k": 1}, "C": {"k": 2}},
}


def build(g, ctx):
    k = ctx.params["k"]
    for i in range(3):
        y1 = 4 + i * 4
        z0 = 0 if k != 1 else 0
        if k == 1:
            g.box(0, 0, i * 8, 32 - i * 8, y1, 32, "rock") if False else g.box(0, 0, 0, 32 - i * 8, y1, 32 - i * 8, "rock")
        elif k == 2:
            g.box(0, 0, i * 10, 32, y1, 32, "rock")
        else:
            g.box(0, 0, i * 8, 32, y1, 32, "rock")
    g.paint(g.exposed_top(), "stone")
    g.speckle(g.exposed_top(), "stone.light", 0.12, seed=1)
    g.bricks(g.is_("rock"), ("rock", "rock.shade", "rock", "stone"), length=5, height=2, seed=2)
    g.grass_cap("grass", depth=1, drip=1, under=("rock",)) if False else None
    g.patches(g.exposed_top(), "grass", scale=4, threshold=0.66)
    sx = 6 if k != 1 else 4
    for t in range(14):
        g.box(sx + t // 3 * 2, 11, 8 + t, sx + t // 3 * 2 + 1, 12, 9 + t, "glow") if k != 2 else None
