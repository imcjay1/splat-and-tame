"""M_Bounce: the bounce pad, 6 x 6 x 1.25 studs: a fat cushion on a spring drum that sinks, holds its breath and pops.
Parts: Body, Coil, Cushion."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Bounce", (24, 8, 24), ["Body", "Coil", "Cushion"], budget=700, voxel=0.25, palettes=ISLES)
MACHINE = {
    "kind": "Bounce", "radius": 65, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Coil", "j": (12, 2, 12)}, {"n": "Cushion", "j": (12, 3, 12)}],
    "spots": {"top": (12, 5, 12)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 12, 12, 11.8, 0, 2, "stone", step=2)
        octagon(g, 12, 12, 11.8, 0, 1, "stone.shade", step=2)
        for x, z in ((10, 0), (10, 22), (0, 10), (22, 10)):
            g.box(x, 0, z, x + (4 if z in (0, 22) else 2), 3, z + (2 if z in (0, 22) else 4), "gold")
    elif v == "Coil":
        g.fill(disc2(g, 12, 12, 7.2, 1, 3), "metal")
        g.fill(disc2(g, 12, 12, 6.2, 2, 3), "metal.light")
    else:                                                                 # top 1.25 studs: feet stand at 1 and it sinks
        g.fill(disc2(g, 12, 12, 9.0, 3, 5), "accent")
        g.fill(disc2(g, 12, 12, 9.0, 3, 4), "accent.shade")
        dx, dz = np.abs(g.X + 0.5 - 12), g.Z + 0.5 - 12                   # chevrons: up you go
        chev = (np.abs(dz + 2.5 - dx * 0.9) < 1.4) & (dx < 5.2)
        chev2 = (np.abs(dz - 1.8 - dx * 0.9) < 1.4) & (dx < 5.2)
        g.paint((g.Y == 4) & (chev | chev2) & (np.hypot(g.X + 0.5 - 12, g.Z + 0.5 - 12) < 8), "trim")
