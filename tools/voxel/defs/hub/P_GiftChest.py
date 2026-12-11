"""P_GiftChest_A: daily gift chest on its plinth: 6 x 6 studs, 9 studs tall. Domed plank lid, gold bands, lock plate and a
big ribbon bow on top in the accent colour, with a few glow sparks (tiny Neon). Front faces -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_GiftChest",
    "category": "prop",
    "tags": ["chest", "plot", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (12, 18, 12),
    "budget": 900,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.chamfer_box(0, 0, 0, 12, 2, 12, "stone", corner=2)
    g.chamfer_box(1, 2, 1, 11, 5, 11, "stone", corner=1)
    ashlar(g, g.is_("stone"), course=2, lens=(4, 5, 3), seed=8, joint_chance=0.5)
    g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    g.chamfer_box(1, 5, 1, 11, 11, 11, "wood", corner=1)                    # body
    for y, ins in ((11, 0), (12, 1), (13, 2), (14, 3)):                     # domed lid
        g.box(1 + ins * 0, y, 1 + (1 if ins >= 2 else 0), 11 - ins * 0, y + 1, 11 - (1 if ins >= 2 else 0), "wood")
    for y, ins in ((12, 1), (13, 2), (14, 3)):
        g.box(1, y, 1, 1 + 0, y + 1, 11, None) if False else None
    ch = g.is_("wood")
    boards_y(g, ch, width=2, seed=11, grain=0.1)
    for x in (3, 8):
        g.paint(region(g, x, 5, 0, x + 2, 15, 12) & ch, "gold")
    g.paint(region(g, 1, 5, 1, 11, 6, 11) & ch, "bark")
    g.box(4, 7, 0, 8, 11, 1, "gold")
    g.paint(region(g, 5, 8, 0, 7, 10, 1), "gold.shade")
    # ribbon bow on top
    g.box(5, 15, 4, 7, 16, 8, "accent")
    g.box(3, 15, 5, 5, 17, 7, "accent")
    g.box(7, 15, 5, 9, 17, 7, "accent")
    g.box(5, 16, 5, 7, 17, 7, "accent.light")
    g.paint(g.is_("accent") & (g.Y == 15), "accent.shade")
    for (x, y, z) in ((2, 16, 3), (10, 15, 9), (6, 17, 2)):
        g.set(x, y, z, "glow")
