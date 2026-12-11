"""Floating mini islets for sky stages (K_SkyRock-style set dressing): A grassy islet with a flower, tufts and a
mushroom, B islet with a tiny round tree and a bush, C islet with a small crystal and a cairn. Hanging rocky tip,
2-voxel grass cap. 12 x 12 studs, 12 tall including the hanging tip."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_FloatRock", "category": "rock", "tags": ["decor", "sky", "islet"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (24, 38, 24),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 12
    g.stepped_frustum(c, c, 1.6, 10.5, 0, 17, "rock", wobble=0.14, seed=g.seed + 2)
    g.stepped_frustum(c, c, 10.5, 10.5, 17, 20, "soil")
    g.strata([(6, "rock.shade"), (11, "rock"), (15, "soil.shade"), (20, "soil")], wobble=1, scale=4.0)
    g.grass_cap("grass", depth=2, drip=4, drip_chance=0.7, light_chance=0.1, under=("soil", "soil.shade", "rock", "rock.shade"))
    g.paint(g.is_any("grass", "grass.light", "grass.shade") & (g.Y < 14), "rock")
    top = 20
    # a few nicks hanging under the rim
    if v == "A":
        flower(g, c - 3, top, c - 2, 6, "flower_a", "gold")
        flower(g, c + 4, top, c + 1, 4, "flower_b", "cloth", leaf=False)
        tuft(g, c + 1, top, c - 5, 3); tuft(g, c - 6, top, c + 3, 3, "leaf.light"); tuft(g, c + 6, top, c - 4, 2)
        # mushroom
        g.box(c + 1, top, c + 4, c + 3, top + 3, c + 6, "trim")
        g.chamfer_box(c - 1, top + 3, c + 2, c + 5, top + 6, c + 8, "roof", corner=1, top=1)
        g.set(c + 1, top + 5, c + 3, "trim"); g.set(c + 3, top + 5, c + 6, "trim")
    elif v == "B":
        g.box(c - 1, top, c - 1, c + 1, top + 7, c + 1, "bark")
        g.ellipsoid(c, top + 11, c, 5, 4.6, 5, "leaf", wobble=0.15, seed=g.seed + 5)
        m = g.is_("leaf")
        tone(g, top_layer(m) & m & (noise.hash3(g.X, g.Y, g.Z, 3) < 0.5), "light")
        tone(g, bottom_layer(m) & m, "shade")
        g.speckle(m, "flower_a", 0.05, seed=3)
        bush(g, c + 6, top, c - 4, 3, 2.5, 3, "leaf", seed=2, dots="flower_b")
        tuft(g, c - 6, top, c + 4, 3)
    else:
        crystal(g, c - 3, c + 1, top, 4, 12, -1, 0, "flower_a")
        crystal(g, c + 1, c - 2, top, 3, 8, 1, 0, "flower_a")
        g.box(c - 3, top + 2, c + 1, c - 2, top + 8, c + 2, "glow")
        for i, (w, h, ox) in enumerate(((6, 3, 0), (4, 2, 1), (3, 2, 0))):
            pass
        yy = top
        for w, h, ox, oz, r in ((7, 3, 4, 3, "rock"), (5, 2, 5, 3, "rock.light"), (3, 2, 4, 3, "rock")):
            g.ellipsoid(c + ox + 1, yy + h / 2, c + oz + 3, w / 2, h / 2 + 0.3, w / 2, r)
            yy += h - 1
        tuft(g, c - 7, top, c + 4, 3); tuft(g, c + 2, top, c + 7, 2, "leaf.light")
