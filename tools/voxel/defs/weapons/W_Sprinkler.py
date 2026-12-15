"""W_Sprinkler: tier 2. A garden-sprinkler squirter: green body, a four-spout sprinkler head round the nozzle
(orange cross with blue tips), an orange pump slide and an upright glowing paint bottle on top with a yellow
collar and cap. 5 studs long as built."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _blasters import *  # noqa: E402,F401,F403

SIZE = (10, 15, 20)
META = meta("W_Sprinkler", SIZE, grip_v=(5, 2, 14.5), muzzle_v=(5, 6.5, 0), budget=1800)


def build(g, ctx):
    cx, cy = 5, 6.5
    g.chamfer_box(1, 3, 6, 9, 10, 18, "grass", corner=1, top=1, bottom=1)
    g.paint(region(g, 0, 9, 0, 10, 10, 20), "grass.light")
    g.box(2, 4, 18, 8, 9, 19, "grass.shade")
    # sprinkler head: a hub, a cross of spouts with blue tips, a dark mouth
    tube_z(g, cx, cy, 3, 6, 1.8, "cloth2")
    g.box(0, 6, 1, 10, 7, 3, "orange")
    g.box(4, 2, 1, 6, 11, 3, "orange")
    for x0, y0, x1, y1 in ((0, 5, 1, 8), (9, 5, 10, 8), (3, 1, 7, 2), (3, 11, 7, 12)):
        g.box(x0, y0, 0, x1, y1, 3, "accent2")
    tube_z(g, cx, cy, 0, 3, 1.6, "cloth2")
    mouth(g, cx, cy, 0.9)
    # pump slide
    g.chamfer_box(2, 1, 5, 8, 3, 13, "orange", corner=1)
    ribs_z(g, region(g, 2, 1, 5, 8, 3, 13), "orange", "orange.shade")
    # grip and trigger
    grip(g, cx, 13, 0, 4, 4, 3, "ink", rake=2, cap="ink.light")
    g.box(4, 2, 11, 6, 3, 13, "cloth2")
    # upright paint bottle
    tube_y(g, cx, 12, 10, 11, 3.0, "cloth2")
    tube_y(g, cx, 12, 11, 14, 2.6, "glow")
    tube_y(g, cx, 12, 14, 15, 1.6, "cloth2")
    drips(g, cx, 5, 0, (-1, 0), (2, 1))
    splat(g, cx, 6.5, (1, 8), 12, 2.0, "cloth2")
