"""O_BeehiveTree_A / B: a fat old tree with a big hanging beehive on a branch, honey dripping, a few bees (A: one hive, B: a
hive and a second small one in a hollow, more bees). 18 x 22 x 14 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_BeehiveTree",
    "category": "prop",
    "tags": ["tree", "hive", "solid"],
    "island": "meadow",
    "islands": ["meadow"],
    "size": lambda p, tile: (44, 62, 34) if p["variant"] == "C" else (36, 44, 28),
    "budget": 4200,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def hive(g, cx, ytop, cz, k=1.0):
    radii = [1.5, 3.0, 4.2, 5.0, 5.2, 4.8, 4.0, 3.0, 2.0]
    for i, r in enumerate(radii):
        y = ytop - i
        g.cylinder(cx, cz, r * k, y, y + 1, "gold" if i % 2 else "gold.light")
    g.paint(g.is_("gold") & (g.Y <= ytop) & (g.Y > ytop - 9) & (np.abs(g.X - cx) < 7) & (g.Y % 2 == 0) & (g.Z < cz), "gold.shade")
    g.box(cx - 1, ytop - 5, cz - 6, cx + 1, ytop - 3, cz - 4, "bark.shade") if False else None
    g.set(cx, ytop - 5, int(cz - 5 * k) - 1, "bark.shade")
    g.set(cx - 1, ytop - 5, int(cz - 5 * k) - 1, "bark.shade")
    g.set(cx, ytop - 4, int(cz - 5 * k) - 1, "bark.shade")
    g.set(cx - 1, ytop - 4, int(cz - 5 * k) - 1, "bark.shade")


def build(g, ctx):
    W, Hh, D = g.shape
    C = ctx.params["variant"] == "C"
    B = ctx.params["variant"] in ("B", "C")
    dy = 12 if C else 0                                         # C: about 31 studs tall
    cx, cz = (14, 17) if C else (12, 14)
    for y in range(0, 26 + dy):
        r = 4.8 - (y * 1.2) / (26.0 + dy) + (1.6 if y < 4 else 0.0) * (4 - y) / 4.0 if y < 4 else 4.8 - (y * 1.2) / (26.0 + dy)
        g.cylinder(cx, cz, max(r, 3.2), y, y + 1, "bark")
    # roots
    for a in range(0, 360, 60):
        x = int(cx + 5.5 * np.cos(np.radians(a))); z = int(cz + 5.5 * np.sin(np.radians(a)))
        g.box(x - 1, 0, z - 1, x + 1, 2, z + 1, "bark")
    # branch to the right, hive hangs from it
    for i in range(14):
        g.box(cx + 3 + i, 22 + dy + i // 4, cz - 1, cx + 4 + i, 24 + dy + i // 4, cz + 1, "bark")
    # canopy
    for (x, y, z, rx, ry, rz) in ((cx, 36 + dy, cz, 11 + C * 2, 7, 11 + C * 2), (cx - 6, 32 + dy, cz + 2, 7, 5, 7), (cx + 4, 38 + dy, cz - 3, 7, 5, 7), (cx + 1, 40 + dy + C * 3, cz + 3, 6, 4, 6), (cx - 2, 44 + dy, cz - 2, 6, 4, 6) if C else (cx, 36, cz, 1, 1, 1)):
        g.ellipsoid(x, y, z, rx, ry, rz, "leaf", wobble=0.09, seed=int(x + y))
    lf = g.is_("leaf")
    g.paint(lf & (H(g, g.X, g.Y, g.Z, 31) > 0.78), "leaf.light")
    g.paint(lf & (H(g, g.X, g.Y, g.Z, 32) < 0.25), "leaf.shade")
    g.paint(lf & (H(g, g.X, g.Y, g.Z, 33) > 0.96), "flower_a")
    b = g.is_("bark")
    g.paint(b & (((g.X * 2 + g.Y) // 3) % 3 == 0), "bark.shade")
    g.paint(b & (H(g, g.X, g.Y, g.Z, 8) > 0.85), "bark.light")
    hive(g, cx + 14, 22 + dy, cz)
    g.box(cx + 13, 22 + dy, cz - 1, cx + 15, 24 + dy, cz + 1, "bark")
    # honey drips down from the hive foot
    for (dx, dz, ln) in ((-1, -3, 3), (2, 2, 2), (4, -1, 3)):
        g.box(cx + 14 + dx, 14 + dy - ln, cz + dz, cx + 15 + dx, 14 + dy, cz + dz + 1, "gold")
    # bees: 2 x 1 x 1 voxels, gold with a dark mid stripe
    spots = [(cx + 10, 17 + dy, cz - 6), (cx + 21, 19 + dy, cz - 2), (cx + 18, 25 + dy, cz + 5)]
    if B:
        spots += [(cx + 8, 12 + dy, cz + 4), (cx + 22, 14 + dy, cz - 5)]
    for (x, y, z) in spots:
        g.set(x, y, z, "gold"); g.set(x + 1, y, z, "bark")
    if B:
        # hollow in the trunk front with a small hive
        g.box(cx - 2, 8, cz - 6, cx + 2, 14, cz - 3, None)
        g.box(cx - 2, 8, cz - 3, cx + 2, 14, cz - 2, "bark.shade")
        hive(g, cx, 13, cz - 3, k=0.55)
    # flowers at the base
    for (x, z) in ((3, 6), (6, 20), (20, 5), (2, 14), (22, 22), (30, 8)):
        g.box(x, 0, z, x + 2, 1, z + 2, "grass")
        g.set(x, 1, z, "flower_a"); g.set(x + 1, 1, z + 1, "flower_b")
