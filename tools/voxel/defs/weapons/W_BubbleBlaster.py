"""W_BubbleBlaster: tier 3. A pink bubble blaster: a wide blue trumpet nozzle with a big dark mouth, a round
glowing paint globe on a gold collar, a blue pump slide and a gold plunger with a blue knob at the back.
5.5 studs long as built."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (12, 18, 22)
META = meta("W_BubbleBlaster", SIZE, grip_v=(6, 2, 15.5), muzzle_v=(6, 7.5, 0), budget=2200)


def build(g, ctx):
    cx, cy = 6, 7.5
    g.chamfer_box(2, 3, 7, 10, 11, 19, "accent", corner=1, top=1, bottom=1)
    g.paint(region(g, 0, 10, 0, 12, 11, 22), "accent.light")
    g.paint(region(g, 0, 3, 0, 12, 4, 22), "accent.shade")
    # trumpet nozzle
    cone_z(g, cx, cy, 0, 7, 4.3, 1.9, "accent2.light")
    tube_z(g, cx, cy, 0, 1, 4.6, "accent2")
    mouth(g, cx, cy, 3.0)
    # pump slide
    g.chamfer_box(3, 1, 6, 9, 3, 15, "accent2", corner=1)
    ribs_z(g, region(g, 3, 1, 6, 9, 3, 15), "accent2", "accent2.light")
    # grip and trigger
    grip(g, cx, 14, 0, 4, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(5, 2, 12, 7, 3, 14, "gold")
    # paint globe on a collar
    tube_y(g, cx, 13, 10, 12, 2.6, "gold")
    ball(g, cx, 14.5, 13, 3.6, "glow")
    g.paint(region(g, 0, 14, 0, 12, 15, 22) & ((g.X - cx + 0.5) ** 2 + (g.Z - 13 + 0.5) ** 2 >= 9.0), "gold")
    # plunger at the back
    tube_z(g, cx, cy, 19, 21, 1.4, "gold")
    tube_z(g, cx, cy, 21, 22, 2.3, "accent2")
    drips(g, cx, 3, 0, (-2, 0, 2), (2, 3, 1))
