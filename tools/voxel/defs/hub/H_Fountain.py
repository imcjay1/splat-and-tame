"""H_Fountain_A: hub plaza centrepiece and Golden Flock gathering ring, 24 studs across. A wide low ring dais with a gold
inlay band (the flock gathers on it), a stone basin with a Glass water surface, a tiered pedestal with a bowl, and a
golden bird perched on top. Walkable ring: ground_y 1 stud; the basin and pedestal are solid. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "H_Fountain",
    "category": "prop",
    "tags": ["fountain", "hub", "walkable", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (48, 30, 48),
    "ground_y": 2,
    "budget": 3000,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    c = 24.0
    r = np.sqrt((g.X + 0.5 - c) ** 2 + (g.Z + 0.5 - c) ** 2)
    ang = np.arctan2(g.Z + 0.5 - c, g.X + 0.5 - c)
    wedge = ((ang + np.pi) / (2 * np.pi) * 32).astype(int)
    # ring dais (walkable, 1 stud high) with a low outer kerb step
    g.fill((r < 23.8) & (g.Y < 1), "stone")
    g.fill((r < 22.0) & (g.Y == 1), "path")
    dais = g.is_any("stone", "path")
    g.paint(dais & (g.Y == 0) & (wedge % 2 == 0), "stone.light")
    g.paint(dais & (g.Y == 0) & (r > 22.0), "stone.shade")
    # gold inlay band, a dotted inner ring and flagstone pattern on the flock ring
    g.paint(dais & (g.Y == 1) & (r > 17.2) & (r <= 19.4), "gold")
    g.paint(dais & (g.Y == 1) & (r > 17.2) & (r <= 19.4) & (H(g, g.X, g.Z, 0, 41) < 0.2), "gold.light")
    g.paint(dais & (g.Y == 1) & (r > 19.4) & (r <= 20.4), "path.shade")
    g.paint(dais & (g.Y == 1) & (r > 16.2) & (r <= 17.2), "path.shade")
    fl = ((np.floor(ang / (2 * np.pi) * 40).astype(int)) + (np.floor(r / 3).astype(int))) % 2
    g.paint(dais & (g.Y == 1) & (r > 20.4) & (r < 22.0) & (fl == 0), "path.light")
    g.paint(dais & (g.Y == 1) & (r > 20.4) & (r < 22.0) & (fl == 1), "path")
    g.paint(dais & (g.Y == 1) & (r <= 16.2) & (fl == 0), "path.light")
    # basin: wall ring r 9..13, 3 voxels high; floor and water
    g.fill((r < 13.2) & (g.Y >= 1) & (g.Y < 5), "stone")
    g.fill((r < 9.6) & (g.Y >= 2) & (g.Y < 5), None)
    g.fill((r < 9.6) & (g.Y == 3), "water")
    basin = g.is_("stone") & (g.Y >= 1) & (r < 13.5)
    ashlar(g, basin & (r > 9.4), course=1, lens=(3, 4), seed=3, joint_chance=0.4)
    g.paint(basin & (g.Y == 4) & (r > 9.6), "stone.light")                         # coping
    g.paint(basin & (g.Y == 4) & (r > 9.6) & (wedge % 4 == 0), "gold") if False else None
    # pedestal tiers: column, bowl, upper column
    g.fill((r < 3.6) & (g.Y >= 2) & (g.Y < 12), "stone")
    g.fill((r < 6.4) & (g.Y >= 10) & (g.Y < 12), "stone")
    g.fill((r < 5.0) & (g.Y == 12), "stone")
    g.fill((r < 4.0) & (g.Y == 12), None)
    g.fill((r < 4.0) & (g.Y == 12), "water")
    g.fill((r < 1.8) & (g.Y >= 12) & (g.Y < 18), "stone")
    ped = g.is_("stone") & (r < 6.6) & (g.Y >= 2)
    ashlar(g, ped & (g.Y < 12), course=2, lens=(2, 3), seed=4, joint_chance=0.5)
    g.paint(ped & (g.Y >= 10) & (g.Y < 12) & (r > 3.8), "stone.light")
    g.paint(ped & (g.Y == 12) & (r > 4.0), "gold")
    # water spills from the bowl lip: four short Glass streams down to the basin
    for ax, az in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        x, z = int(c + ax * 6.0 - (1 if ax < 0 else 0)), int(c + az * 6.0 - (1 if az < 0 else 0))
        g.box(x if ax else x, 5, z if az else z, x + 1, 10, z + 1, "water") if False else None
        for y in range(4, 10):
            xx, zz = int(c + ax * 6.4 - (1 if ax < 0 else 0)), int(c + az * 6.4 - (1 if az < 0 else 0))
            g.set(xx, y, zz, "water")
    # golden bird: body, head, beak, tail and wings, with a Neon eye-spark
    cx, cz = 24, 24
    g.ellipsoid(cx, 21.0, cz, 3.2, 2.4, 2.4, "gold")
    g.ellipsoid(cx + 2.4, 24.0, cz, 1.7, 1.7, 1.6, "gold")
    g.box(cx + 4, 23, cz - 1, cx + 6, 24, cz + 1, "cloth")                      # beak
    g.box(cx - 6, 21, cz - 1, cx - 3, 23, cz + 1, "gold.shade")                  # tail
    g.box(cx - 2, 21, cz - 5, cx + 2, 24, cz - 2, "gold.light")                  # wings
    g.box(cx - 2, 21, cz + 2, cx + 2, 24, cz + 5, "gold.light")
    g.set(cx + 3, 25, cz - 1, "ink")
    g.set(cx + 3, 25, cz, "glow")
    g.box(cx - 3, 18, cz - 1, cx + 3, 19, cz + 1, "gold.shade")                  # perch
    gd = g.is_any("gold")
    g.paint(gd & (H(g, g.X, g.Y, g.Z, 42) > 0.85) & (g.Y > 12), "gold.light")
