"""P_SpawnPad_A: spawn pad, a round paint-splat 6 x 6 studs, 0.5 stud high, F tier (0.25 voxels). Irregular splat outline
with eight lobes and scattered droplets, a trim and accent target in the middle and four gold studs. Walkable, ground_y
= 0.5 stud. Anchor = pad centre at ground level."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "structures"))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "P_SpawnPad",
    "category": "tile",
    "tags": ["spawn", "walkable", "plot"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (28, 2, 28),
    "voxel": 0.25,
    "ground_y": 2,
    "budget": 500,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    c = W / 2.0
    dx, dz = g.X + 0.5 - c, g.Z + 0.5 - c
    r = np.sqrt(dx ** 2 + dz ** 2)
    ang = np.arctan2(dz, dx)
    lobes = 1 + 0.16 * np.cos(ang * 8 + 0.6) + 0.07 * np.cos(ang * 5 + 2.0)
    g.fill((r < 11.2 * lobes) & (g.Y < 2), "accent")
    # droplets
    rng = np.random.default_rng(g.seed)
    for _ in range(14):
        a = rng.uniform(0, 2 * np.pi)
        d = rng.uniform(12.0, 13.5)
        rr = rng.choice([1, 1, 2])
        x, z = int(c + d * np.cos(a)), int(c + d * np.sin(a))
        g.box(x, 0, z, x + int(rr), 1, z + int(rr), "accent")
    sp = g.is_("accent")
    g.paint(sp & (r > 8.2) & (r < 9.6) & (g.Y == 1), "flower_b")
    g.paint(sp & (r < 7.0) & (g.Y == 1), "trim")
    g.paint(sp & (r < 5.0) & (g.Y == 1), "accent.light")
    g.paint(sp & (r < 3.0) & (g.Y == 1), "flower_a")
    g.paint(sp & (r < 1.3) & (g.Y == 1), "trim")
    g.paint(sp & (g.Y == 1) & (H(g, g.X, g.Z, 0, 53) < 0.05), "accent.shade")
    for ax, az in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        x, z = int(c + ax * 9.6 - (1 if ax < 0 else 0) - 0.5), int(c + az * 9.6 - (1 if az < 0 else 0) - 0.5)
        g.box(x, 1, z, x + 2, 2, z + 2, "gold")
