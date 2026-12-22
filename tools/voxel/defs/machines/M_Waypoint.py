"""M_Waypoint: the stage travel pad, 8 x 8 x 1 studs: a compass whose rune ring lifts, turns one notch and settles. The
top is 1 stud up, as before. Parts: Body, Ring, Star."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Waypoint", (32, 4, 32), ["Body", "Ring", "Star"], budget=700, voxel=0.25, palettes=ISLES)
MACHINE = {
    "kind": "Waypoint", "radius": 60, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Ring", "j": (16, 3, 16)}, {"n": "Star", "j": (16, 3, 16)}],
    "spots": {"top": (16, 4, 16)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        octagon(g, 16, 16, 15.8, 0, 2, "stone", step=2)
        octagon(g, 16, 16, 14.2, 2, 3, "stone.light", step=2)
        octagon(g, 16, 16, 15.8, 0, 1, "stone.shade", step=2)
        for x, z in ((14, 0), (14, 30), (0, 14), (30, 14)):               # four accent tabs: the compass points
            g.box(x, 1, z, x + (4 if z in (0, 30) else 2), 3, z + (2 if z in (0, 30) else 4), "accent")
        g.fill(disc2(g, 16, 16, 6.2, 2, 3), "path")
    elif v == "Ring":
        g.fill(disc2(g, 16, 16, 12.6, 3, 4, inner=8.6), "stone")
        for a in range(8):
            t = a * np.pi / 4
            x, z = int(round(16 + 10.6 * np.cos(t) - 1)), int(round(16 + 10.6 * np.sin(t) - 1))
            g.box(x, 3, z, x + 2, 4, z + 2, "glow")
    else:
        dx, dz = np.abs(g.X + 0.5 - 16), np.abs(g.Z + 0.5 - 16)
        long_ = (dx * 3.2 + dz < 7.6) | (dz * 3.2 + dx < 7.6)
        g.fill((long_ | (dx + dz < 5)) & (g.Y == 3), "accent")
        g.paint((dx + dz < 2.4), "accent.light")
