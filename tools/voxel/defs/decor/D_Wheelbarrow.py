"""Wheelbarrows: A plain wooden barrow, B loaded with soil and flowers, C loaded with paint pots. Wheel at the
front (-Z), handles toward the back. 5 x 12 studs, 7 tall."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from voxkit import noise
from _helpers_decor import *

META = {"name": "D_Wheelbarrow", "category": "prop", "tags": ["decor", "wheelbarrow"], "island": "any",
        "islands": ["meadow", "candy", "crystal", "storm"], "size": (12, 14, 24),
        "variants": {"A": {}, "B": {}, "C": {}}}


def build(g, ctx):
    v = variant(ctx)
    c = 6
    # tray: wider at the top, tapering down, open top
    for y in range(4, 9):
        inset = 2 - (y - 4) // 2
        g.box(inset, y, 3, 12 - inset, y + 1, 17, "roof" if v != "A" else "wood")
    g.box(3, 4, 3, 9, 5, 17, "wood") if False else None
    tray = g.solid
    g.fill(tray & (g.X > 1 + (8 - g.Y) // 2 * 0 + 1) & (g.X < 10) & (g.Y >= 5) & (g.Z > 3) & (g.Z < 16), None)
    # re-add the floor
    g.box(3, 4, 3, 9, 5, 17, "roof" if v != "A" else "wood")
    m = g.solid
    g.paint(m & (g.Y == 8), "metal") if v == "C" else None
    bevel_tone(g, m)
    # wheel on the front, between two forks
    wheel(g, c, 3, 3, 2, 4, rim="bark.shade", spoke="wood", hub="metal", spokes=False) if False else None
    g.fill(((g.X + .5 - c) ** 2 + (g.Y + .5 - 3.5) ** 2 <= 11) & (g.Z >= 1) & (g.Z < 4), "bark.shade")
    g.fill(((g.X + .5 - c) ** 2 + (g.Y + .5 - 3.5) ** 2 <= 2.5) & (g.Z >= 1) & (g.Z < 4), "metal")
    for x in (3, 8):
        g.box(x, 3, 1, x + 1, 6, 5, "bark")
    # legs and handles
    for x in (2, 9):
        g.box(x, 0, 15, x + 1, 5, 17, "bark")
        g.box(x, 5, 12, x + 1, 7, 24, "bark")
    g.box(2, 6, 17, 3, 7, 24, "bark.light") if False else None
    if v == "B":
        g.box(2, 8, 4, 10, 10, 16, "soil.shade")
        g.speckle(g.is_("soil.shade") & (g.Y == 9), "soil", 0.4, seed=1)
        for i, (x, z) in enumerate(((3, 6), (6, 10), (8, 7), (4, 13), (7, 14))):
            flower(g, x, 10, z, 2 + i % 3, ("flower_a", "flower_b", "cloth")[i % 3], "gold", leaf=False)
        for x, z in ((3, 9), (8, 12), (5, 5)):
            tuft(g, x, 10, z, 2)
    elif v == "C":
        for i, (x, z, col) in enumerate(((3, 5, "flower_a"), (6, 8, "cloth"), (3, 11, "roof"), (7, 13, "flower_b"))):
            g.box(x, 8, z, x + 3, 12, z + 3, col)
            g.box(x, 8, z, x + 3, 9, z + 3, col + ".shade")
            g.box(x, 11, z, x + 3, 12, z + 3, col + ".light")
            g.set(x + 1, 12, z + 1, col)
            g.set(x + 2, 10, z - 1, col)  # drip
        g.box(2, 8, 4, 10, 9, 16, "wood.shade") if False else None
