"""M_Nest: the Paint Nest, 5 x 4 x 5 studs: a tree stump with a woven nest in it that rocks as if something inside is
dreaming. The pod sits at `pod`, 3 studs up, as before. Parts: Body (stump), Bowl, Sprig (three leaves that bob)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_Nest", (20, 18, 20), ["Body", "Bowl", "Sprig"], budget=900, voxel=0.25)
MACHINE = {
    "kind": "Nest", "radius": 60, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Bowl", "j": (10, 8, 10)}]
             + [{"n": "Sprig", "i": i, "j": (10 - 8 * float(np.sin(np.radians(a))), 3, 10 - 8 * float(np.cos(np.radians(a)))), "at": [0, 0, 0, a]}
                for i, a in ((1, 40), (2, 165), (3, 275))],
    "mount": (10, 12, 10), "mountParent": "Bowl",
    "spots": {"pod": (10, 12, 10)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        dx, dz = (g.X // 2) * 2 + 1 - 10, (g.Z // 2) * 2 + 1 - 10         # half-stud steps: half the triangles
        a, d = np.arctan2(dz, dx), np.hypot(dx, dz)
        g.fill((d < 6.6 + 1.6 * np.clip(1 - g.Y / 4, 0, 1) * (1 + np.cos(a * 5)) * (g.Y < 4)) & (g.Y < 8), "bark")
        g.paint((((a * 9 / np.pi).astype(int)) % 3 == 0), "bark.light")
        g.fill((d < 6.6) & (g.Y == 8), "wood")
        g.fill((d < 6.8) & (d > 5.6) & (g.Y == 7), "accent2")              # a painted band
    elif v == "Bowl":
        for y, r, c in ((9, 6.4, "wood.shade"), (10, 6.4, "wood.shade"), (11, 8.2, "bark.light"), (12, 9.2, "wood.shade"), (13, 9.2, "wood.shade")):
            g.fill(disc2(g, 10, 10, r, y, y + 1), c)
        g.fill(disc2(g, 10, 10, 6.6, 12, 14), None)
        g.fill(disc2(g, 10, 10, 6.6, 11, 12), "trim")
        dx, dz = g.X + 0.5 - 10, g.Z + 0.5 - 10
        ang = ((np.arctan2(dz, dx) + np.pi) * 6 / np.pi).astype(int)
        g.paint(g.is_any("wood.shade", "bark.light") & ((ang + g.Y // 2) % 3 == 0), "wood")
        for x, z, h in ((2, 9, 2), (17, 6, 3), (9, 17, 2), (5, 3, 3), (14, 16, 2)):   # loose twigs
            g.box(x, 13, z, x + 1, 13 + h, z + 1, "wood.light")
        for x, z in ((4, 14), (15, 13), (10, 1)):
            g.box(x, 13, z, x + 2, 15, z + 2, "accent")
    else:
        g.box(9, 0, 1, 11, 6, 2, "leaf")
        g.box(7, 4, 0, 10, 7, 2, "leaf.light")
        g.box(10, 6, 0, 13, 9, 2, "leaf")
