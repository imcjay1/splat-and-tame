"""W_PrismLauncher: tier 6, the top tier. A white and gold launcher: a long crystal-blue barrel with gold
rings and a gold flared mouth, a big glowing paint crystal on a gold collar, glowing side tubes, pink side
panels, blue tail fins, a blue pump slide and a gold crest. 8 studs long as built."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (16, 26, 32)
META = meta("W_PrismLauncher", SIZE, grip_v=(8, 2, 25.5), muzzle_v=(8, 9.5, 0), budget=2500)


def build(g, ctx):
    cx, cy = 8, 9.5
    g.chamfer_box(3, 4, 11, 13, 15, 29, "cloud", corner=1, top=1, bottom=1)
    g.paint(region(g, 0, 4, 0, 16, 5, 32), "gold")
    g.paint(region(g, 0, 14, 0, 16, 15, 32), "gold")
    g.paint(region(g, 0, 7, 14, 16, 12, 26) & ((g.X == 3) | (g.X == 12)), "accent")
    # crystal barrel
    tube_z(g, cx, cy, 2, 12, 2.7, "glass")
    for z0 in (4, 8):
        tube_z(g, cx, cy, z0, z0 + 1, 3.1, "gold")
    cone_z(g, cx, cy, 0, 3, 3.6, 2.8, "gold")
    mouth(g, cx, cy, 1.9)
    # side glow tubes with gold caps
    for tx in (2.0, 14.0):
        tube_z(g, tx, 12, 12, 26, 1.1, "glow")
        tube_z(g, tx, 12, 11, 12, 1.4, "gold")
        tube_z(g, tx, 12, 26, 27, 1.4, "gold")
    # tail fins and crest
    g.box(0, 7, 23, 3, 13, 28, "accent2")
    g.box(13, 7, 23, 16, 13, 28, "accent2")
    g.box(7, 15, 25, 9, 19, 30, "gold")
    # pump slide
    g.chamfer_box(5, 1, 9, 11, 4, 21, "accent2", corner=1)
    ribs_z(g, region(g, 5, 1, 9, 11, 4, 21), "accent2", "accent2.light")
    # grip and trigger
    grip(g, cx, 24, 0, 5, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(7, 3, 21, 9, 4, 23, "gold")
    # paint crystal on a collar
    tube_y(g, cx, 18, 15, 16, 3.6, "gold")
    dx, dy, dz = abs(g.X + 0.5 - cx), abs(g.Y + 0.5 - 20.5), abs(g.Z + 0.5 - 18)
    g.fill((dx + dy * 0.75 + dz <= 4.6) & (g.Y >= 16), "glow")
    drips(g, cx, 6, 0, (-1, 1), (2, 1))
