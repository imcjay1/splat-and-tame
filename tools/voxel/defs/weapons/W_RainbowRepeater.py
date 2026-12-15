"""W_RainbowRepeater: tier 4. A white repeater with three coloured squirt nozzles in a gold ring, rainbow
stripes down both sides, a glowing paint drum on top banded red, gold and blue, a pink pump slide and a gold
crank knob. 6.5 studs long as built."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (12, 18, 26)
META = meta("W_RainbowRepeater", SIZE, grip_v=(6, 2, 19.5), muzzle_v=(6, 7.6, 0), budget=2500)

RAINBOW = ("berry", "orange", "gold", "grass", "accent2", "sky")


def build(g, ctx):
    cx, cy = 6, 7.5
    g.chamfer_box(2, 3, 8, 10, 11, 23, "cloud", corner=1, top=1, bottom=1)
    for i, role in enumerate(RAINBOW):
        z0 = 9 + i * 2
        g.paint(region(g, 0, 5, z0, 12, 9, z0 + 2) & ((g.X == 2) | (g.X == 9)), role)
    g.paint(region(g, 0, 3, 0, 12, 4, 26), "cloud.shade")
    # three nozzles in a ring
    for (bx, by, role) in ((4.2, 6.4, "berry"), (7.8, 6.4, "accent2"), (6, 9.5, "gold")):
        tube_z(g, bx, by, 1, 8, 1.5, role)
        tube_z(g, bx, by, 0, 1, 1.2, role)
        mouth(g, bx, by, 0.75)
    tube_z(g, cx, cy, 2, 3, 4.6, "gold")
    tube_z(g, cx, cy, 6, 8, 4.4, "cloud.shade")
    g.fill(region(g, 0, 0, 0, 12, 18, 8) & g.is_("gold") & (((g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - cy) ** 2) < 3.4 ** 2) & (g.Z == 2), None)
    for (bx, by, role) in ((4.2, 6.4, "berry"), (7.8, 6.4, "accent2"), (6, 9.5, "gold")):
        tube_z(g, bx, by, 2, 3, 1.5, role)
    # pump slide
    g.chamfer_box(3, 1, 7, 9, 3, 17, "accent", corner=1)
    ribs_z(g, region(g, 3, 1, 7, 9, 3, 17), "accent", "accent.light")
    # grip, trigger, crank knob
    grip(g, cx, 18, 0, 4, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(5, 2, 16, 7, 3, 18, "gold")
    g.box(10, 8, 15, 12, 10, 17, "gold")
    # paint drum on top, rainbow bands
    tube_z(g, cx, 14, 9, 21, 3.1, "glow")
    for z0, role in ((9, "berry"), (14, "gold"), (19, "accent2")):
        tube_z(g, cx, 14, z0, z0 + 1 + (1 if z0 == 19 else 0), 3.4, role)
    g.box(4, 11, 11, 8, 12, 19, "gold")
    drips(g, 4.2, 5, 0, (0,), (2,))
    drips(g, 7.8, 5, 0, (0,), (1,))
