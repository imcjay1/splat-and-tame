"""Bird houses: A classic gabled bird house on a post with a round door and perch, B wide nesting box hung from a
bracket, C bird house with a little round songbird on the roof. 6 studs wide, 11 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_BirdBox", "category": "prop", "tags": ["decor", "birds"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (16, 28, 12),
        "variants": {"A": {}, "B": {}, "C": {}}}


def gable(g, x0, x1, y0, z0, z1, role):
    depth = z1 - z0
    for i in range(depth // 2 + 1):
        za, zb = z0 - 1 + i, z1 + 1 - i
        if za >= zb:
            break
        g.box(x0 - 1, y0 + i, za, x1 + 1, y0 + i + 1, zb, role)
    g.paint(g.is_(role) & (g.Y % 2 == 1), role + ".light")


def house(g, cx, y0, w, h, door_role="ink"):
    x0, x1, z0, z1 = cx - w // 2, cx + w // 2, 2, 10
    wood_box(g, x0, y0, z0, x1, y0 + h, z1, "wood", axis="x", width=2, seed=3)
    g.box(x0, y0, z0, x0 + 1, y0 + h, z0 + 1, "bark") if False else None
    # round door on the front (-Z)
    g.box(cx - 1, y0 + 3, z0, cx + 1, y0 + 5, z0 + 1, door_role)
    g.box(cx - 2, y0 + 3, z0, cx - 1, y0 + 5, z0 + 1, None) if False else None
    g.set(cx - 2, y0 + 4, z0, "bark") if False else None
    g.box(cx - 1, y0 + 2, z0 - 1, cx + 1, y0 + 3, z0, "bark")  # perch
    g.box(cx - 1, y0 + 2, z0 - 1, cx, y0 + 3, z0 - 0, "bark.light") if False else None
    g.box(cx - 2, y0 + h - 1, z0, cx + 2, y0 + h, z0 + 1, "bark.light") if False else None
    gable(g, x0 - 0, x1 + 0, y0 + h, z0 + 0, z1, "roof")
    return x0, x1


def build(g, ctx):
    v = variant(ctx)
    cx = 8
    if v in "AC":
        post(g, cx - 1, 5, 0, 10, 2, "bark")
        g.chamfer_box(cx - 3, 0, 3, cx + 3, 1, 9, "stone", corner=1) if False else None
        g.box(cx - 2, 13, 4, cx + 2, 14, 8, "bark.shade") if False else None
        house(g, cx, 9, 10, 8)
        g.box(cx - 2, 0, 3, cx + 2, 2, 9, "stone")
        tone(g, top_layer(g.is_("stone")) & g.is_("stone"), "light")
        if v == "C":
            # songbird on the roof ridge: round body, tail, beak, eye
            top = int(np.max(np.where(g.is_any("roof", "roof.light"))[1])) + 1
            by = top
            g.ellipsoid(cx, by + 2, 6, 2.5, 2.2, 2.5, "cloth")
            g.box(cx - 1, by + 2, 3, cx + 1, by + 3, 4, "cloth") if False else None
            g.box(cx - 1, by + 4, 3, cx + 1, by + 5, 5, "flower_a") if False else None
            g.box(cx - 1, by + 1, 9, cx + 1, by + 2, 12, "flower_a.shade") if False else None
            g.set(cx, by + 2, 3, "roof"); g.set(cx - 1, by + 3, 3, "gold") if False else None
            g.set(cx - 1, by + 3, 4, "ink"); g.set(cx + 1, by + 3, 4, "ink")
            g.box(cx - 1, by + 2, 8, cx + 1, by + 3, 10, "cloth.shade")
            g.paint(g.is_("cloth") & (g.Y == by + 1), "trim")
    else:
        # nest box hung on a bracket
        post(g, 2, 5, 0, 24, 2, "bark")
        g.box(2, 22, 5, 14, 24, 7, "bark")
        g.chamfer_box(cx - 2, 0, 3, cx + 4, 1, 9, "stone", corner=1) if False else None
        g.box(1, 0, 3, 5, 2, 9, "stone")
        g.set(11, 21, 6, "metal"); g.set(11, 20, 6, "metal")
        house(g, 11, 12, 8, 7)
        g.box(4, 21, 6, 8, 22, 7, "bark.light") if False else None
