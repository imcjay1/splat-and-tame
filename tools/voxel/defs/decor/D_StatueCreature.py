"""Garden statues of generic sky critters (not pack creatures), carved in stone on a plinth: A a round sitting
critter with pointed ears and a paint-drop on its chest, B a plump bird with a spread tail and folded wings, C a
frog-like hopper with big eyes. Plinth 6 studs square; 9 to 11 studs tall. Mossy tops, gold sparkle on the eyes."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_StatueCreature", "category": "prop", "tags": ["decor", "statue", "solid"], "island": "any",
        "islands": ["meadow_a", "candy_a", "crystal_a", "storm_a", "hub"], "size": (14, 26, 14),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 7
    g.chamfer_box(c - 6, 0, c - 6, c + 6, 3, c + 6, "stone", corner=2)
    g.chamfer_box(c - 5, 3, c - 5, c + 5, 5, c + 5, "stone", corner=1)
    if v == "A":
        g.ellipsoid(c, 10, c, 5, 5, 4.6, "stone")
        g.ellipsoid(c, 17, c - 0.5, 4, 3.8, 3.6, "stone")
        g.box(c - 4, 19, c - 1, c - 2, 24, c + 1, "stone"); g.box(c + 2, 19, c - 1, c + 4, 24, c + 1, "stone")
        g.box(c - 2, 17, c - 4, c - 1, 19, c - 3, "ink"); g.box(c + 1, 17, c - 4, c + 2, 19, c - 3, "ink")
        g.box(c - 1, 15, c - 4, c + 1, 16, c - 3, "ink")
        g.box(c - 1, 8, c - 5, c + 1, 11, c - 4, "accent")           # paint drop on the chest
        g.set(c, 7, c - 5, "accent")
        g.ellipsoid(c - 4, 7, c - 2, 1.8, 1.8, 2.2, "stone"); g.ellipsoid(c + 4, 7, c - 2, 1.8, 1.8, 2.2, "stone")
    elif v == "B":
        g.ellipsoid(c, 11, c, 5, 5.5, 4.4, "stone")
        g.ellipsoid(c, 18, c - 1, 3.2, 3.2, 3.2, "stone")
        g.box(c - 1, 17, c - 5, c + 1, 18, c - 3, "gold")            # beak
        g.box(c - 2, 18, c - 4, c - 1, 19, c - 3, "ink"); g.box(c + 1, 18, c - 4, c + 2, 19, c - 3, "ink")
        # tail fan behind
        for k, x in enumerate((-3, -1, 1, 3)):
            g.box(c + x - 1, 9 + (2 - abs(x) // 2) * 1, c + 4, c + x + 1, 15 + (2 - abs(x)) * 1, c + 6, "stone")
        g.box(c - 1, 22, c - 1, c + 1, 24, c + 1, "stone")           # crest
        g.paint(g.is_("stone") & (g.Z >= c + 4), "stone.shade")
        for dx in (-5, 4):
            g.box(c + dx, 9, c - 2, c + dx + 1, 13, c + 2, "stone.light")  # folded wings
    else:
        # C: a plump frog. Squat body, wide flat head, two eye domes on top with ink pupils, a smile, tucked legs.
        g.ellipsoid(c, 9.5, c + 0.5, 5.6, 4.2, 4.8, "stone")
        g.ellipsoid(c, 12.5, c - 1, 5.0, 2.6, 3.6, "stone")
        for sx in (-3, 3):
            g.ellipsoid(c + sx, 16, c - 1, 2.0, 2.0, 2.0, "stone.light")
            g.box(c + sx - 1, 15, c - 4, c + sx + 1, 17, c - 3, "ink")
        g.box(c - 3, 11, c - 5, c + 3, 12, c - 4, "ink")             # wide smile
        g.set(c - 4, 12, c - 4, "ink"); g.set(c + 3, 12, c - 4, "ink")
        for sx in (-1, 1):                                           # folded back legs and front toes
            g.ellipsoid(c + sx * 5, 7, c + 1, 1.8, 2.2, 3.0, "stone")
            g.box(c + sx * 3 - 1, 5, c - 5, c + sx * 3 + 1, 7, c - 3, "stone.light")
        g.set(c, 9, c - 5, "accent")                                  # paint dab on the belly
        g.set(c - 1, 9, c - 5, "accent"); g.set(c, 10, c - 5, "accent")
    m = g.is_("stone") | g.is_("stone.shade") | g.is_("stone.light")
    g.bricks(m & (g.Y < 5), ("stone", "stone.light", "stone.shade"), 3, 1)
    sm = m & (g.Y >= 5)
    g.planks(sm, ("stone", "stone", "stone.light", "stone"), width=3, axis="y", seed=1)
    top = top_layer(g.solid) & sm
    g.fill(top & (noise.hash3(g.X, g.Y, g.Z, g.seed + 3) < 0.22), "leaf")
    g.paint(g.is_("leaf") & (g.Y < 6), "stone")
