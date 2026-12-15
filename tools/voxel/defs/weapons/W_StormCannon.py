"""W_StormCannon: tier 5. A chunky storm-cloud paint cannon: a dark body with a periwinkle stripe and gold
lightning bolts on both sides, a wide barrel wrapped in sky-blue coils with a gold flared mouth, gold fins, twin
glowing paint canisters on top and a lightning rod with a glowing tip. 7 studs long as built."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (14, 22, 28)
META = meta("W_StormCannon", SIZE, grip_v=(7, 2, 21.5), muzzle_v=(7, 8.5, 0), budget=2500)

BOLT = [(0, 3), (1, 3), (1, 2), (2, 2), (2, 1), (3, 1), (3, 2), (4, 2), (4, 1), (5, 1), (5, 0), (6, 0)]  # (row, col)


def build(g, ctx):
    cx, cy = 7, 8.5
    g.chamfer_box(2, 3, 9, 12, 13, 25, "ink.light", corner=1, top=1, bottom=1)
    g.paint(region(g, 0, 12, 0, 14, 13, 28), "sky")
    g.paint(region(g, 0, 3, 0, 14, 4, 28), "gold")
    # lightning bolts on both sides (rows down from y 11, columns along z from 13)
    for row, col in BOLT:
        y = 11 - row
        for z in (13 + col * 2, 14 + col * 2):
            g.paint(region(g, 0, y, z, 14, y + 1, z + 1) & ((g.X == 2) | (g.X == 11)), "gold")
    # barrel, coils, flared mouth
    tube_z(g, cx, cy, 2, 10, 3.2, "metal.light")
    for z0 in (3, 5, 7):
        tube_z(g, cx, cy, z0, z0 + 1, 3.7, "sky")
    cone_z(g, cx, cy, 0, 2, 4.3, 3.7, "gold")
    mouth(g, cx, cy, 2.5)
    # fins
    g.box(6, 12, 3, 8, 15, 9, "gold")
    g.box(0, 7, 4, 2, 10, 9, "gold")
    g.box(12, 7, 4, 14, 10, 9, "gold")
    # pump slide
    g.chamfer_box(4, 1, 8, 10, 3, 19, "sky", corner=1)
    ribs_z(g, region(g, 4, 1, 8, 10, 3, 19), "sky", "sky.shade")
    # grip and trigger
    grip(g, cx, 20, 0, 4, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(6, 2, 18, 8, 3, 20, "gold")
    # twin paint canisters
    for tx in (3.5, 10.5):
        tube_z(g, tx, 15.5, 12, 21, 1.8, "glow")
        tube_z(g, tx, 15.5, 11, 12, 2.2, "metal")
        tube_z(g, tx, 15.5, 21, 22, 2.2, "metal")
    g.box(4, 13, 13, 10, 14, 20, "metal")
    # lightning rod
    tube_y(g, cx, 24, 13, 19, 0.8, "metal")
    ball(g, cx, 20, 24, 1.5, "glow")
    drips(g, cx, 4, 0, (-1, 1), (2, 3))
