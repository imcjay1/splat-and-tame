"""W_SplatPistol: tier 1, the starter. A stubby blue squirt blaster: a rounded body, a yellow nozzle with an orange
splat ring and a dark mouth, an orange pump slide underneath, a raked grip and a small glowing paint tank on top
held by yellow caps. 4.5 studs long as built (about 2.5 in the hand)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (8, 13, 18)
META = meta("W_SplatPistol", SIZE, grip_v=(4, 2, 13), muzzle_v=(4, 6, 0), budget=1500)


def build(g, ctx):
    cx, cy = 4, 6
    # body: rounded block with a lighter top stripe
    g.chamfer_box(1, 3, 5, 7, 9, 16, "accent2", corner=1, top=1, bottom=1)
    g.paint(region(g, 0, 8, 0, 8, 9, 18), "accent2.light")
    g.box(2, 4, 16, 6, 8, 17, "accent2.shade")                  # rear cap
    # nozzle: yellow tube, orange splat ring, dark mouth
    tube_z(g, cx, cy + 0.5, 2, 5, 1.7, "cloth2")
    tube_z(g, cx, cy + 0.5, 0, 2, 2.3, "orange")
    mouth(g, cx, cy + 0.5, 1.0)
    # pump slide under the nozzle, ribbed
    g.chamfer_box(2, 1, 4, 6, 3, 11, "orange", corner=1)
    ribs_z(g, region(g, 2, 1, 4, 6, 3, 11), "orange", "orange.shade")
    # grip and trigger
    grip(g, cx, 11, 0, 4, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(3, 2, 9, 5, 3, 11, "cloth2")                           # trigger
    # paint tank on top: glowing barrel with caps
    tube_z(g, cx, 10.5, 7, 13, 1.7, "glow")
    tube_z(g, cx, 10.5, 6, 7, 2.0, "cloth2")
    tube_z(g, cx, 10.5, 13, 14, 2.0, "cloth2")
    g.box(3, 9, 8, 5, 10, 12, "cloth2")                           # tank saddle
    drips(g, cx, 4, 0, (-1, 1), (1, 2))
    splat(g, cx, 6, (1, 6), 10, 1.8, "cloth2")
