"""O_RuinTemple_A: a ruined temple colonnade, 30 x 20 studs, 20 studs tall. A stepped platform carrying two rows of fluted
columns, most broken at different heights, an architrave still spanning three of them, a broken back wall with a niche, and
a fallen arch lying on the ground in front, split in two, with drums and blocks scattered. Moss, ivy and flowers. No gate
silhouette on purpose (no upright arch, no passage), no Neon. Front faces -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_RuinTemple",
    "category": "landmark",
    "tags": ["ruin", "set-piece", "solid", "exempt-span"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (60, 40, 40),
    "budget": 5000,
    "variants": {"A": {}},
    "max_col_boxes": 60,
}


def column(g, cx, cz, top, r=2.4, base=6):
    g.cylinder(cx, cz, r + 0.6, base, base + 2, "stone.light")                 # base ring
    g.cylinder(cx, cz, r, base + 2, top, "stone")
    if top > base + 10:
        g.cylinder(cx, cz, r + 0.8, top - 2, top, "stone.light")              # capital
    # broken top edge: ragged
    for dx in (-2, -1, 0, 1, 2):
        for dz in (-2, -1, 0, 1, 2):
            if H(g, np.array([cx + dx]), np.array([cz + dz]), top, 41)[0] < 0.35 and top < 28:
                g.set(int(cx + dx), top - 1, int(cz + dz), None)


def build(g, ctx):
    W, Hh, D = g.shape
    # platform: three steps
    g.chamfer_box(0, 0, 10, W, 2, D, "stone", corner=1)
    g.chamfer_box(2, 2, 12, W - 2, 4, D - 1, "stone", corner=1)
    g.chamfer_box(4, 4, 14, W - 4, 6, D - 2, "stone.light", corner=1)
    # columns: front row z = 20, back row z = 32. heights 0 = stump
    front = [(10, 29), (20, 31), (30, 18), (40, 31), (50, 12)]
    back = [(10, 31), (20, 9), (30, 30), (40, 14), (50, 22)]
    for (x, t) in front:
        column(g, x, 20, t)
    for (x, t) in back:
        column(g, x, 32, t)
    # architrave on the three left front columns, ragged ends, plus a stretch over the back row
    g.box(7, 31, 17, 33, 34, 23, "stone.light")
    g.box(7, 34, 18, 33, 35, 22, "stone")
    g.box(9, 31, 29, 23, 33, 35, "stone.light")
    for x in (10, 20):
        g.set(x, 33, 18, None); g.set(x + 1, 33, 18, None)
    g.box(33, 31, 17, 37, 33, 23, None)
    # fluting on the columns
    cols = g.is_("stone") & (g.Y > 7)
    g.paint(cols & (((g.X * 3 + g.Z * 5) % 4) == 0), "stone.shade")
    # broken back wall with a niche
    wall_h = [9 + int(7 * H(g, np.array([x]), np.array([0]), 0, 43)[0]) if 4 <= x < 30 else 0 for x in range(W)]
    for x in range(4, 30):
        g.box(x, 6, D - 5, x + 1, 6 + max(wall_h[x], 4) + 8, D - 2, "stone")
    g.box(12, 8, D - 5, 20, 17, D - 3, None)
    g.box(12, 8, D - 3, 20, 16, D - 2, "stone.shade")
    # fallen arch lying on the ground in front: stepped ring in the XZ plane, two halves
    cxa, cza, rx, rz = 38, 5, 11.0, 7.0
    dxa, dza = g.X + 0.5 - cxa, g.Z + 0.5 - cza
    ell = np.sqrt((dxa / rx) ** 2 + (dza / rz) ** 2)
    half = (g.Z >= 0) & (g.Z < 10) & (g.Y < 3) & (ell > 0.7) & (ell < 1.0)
    gap = (np.abs(g.X - 40) < 2) & (g.Z > 3)
    g.fill(half & ~gap, "stone")
    ang = np.degrees(np.arctan2(dza / rz, dxa / rx))
    w = (ang // 15).astype(int)
    arch = g.is_("stone") & (g.Z < 10) & (g.Y < 3) & (ell > 0.7)
    g.paint(arch & (w % 2 == 0), "stone.light")
    g.paint(arch & (w % 2 == 1), "stone.shade")
    # drums and blocks, a toppled column
    g.cylinder(14, 6, 2.4, 0, 5, "stone")
    g.cylinder(14, 6, 2.4, 0, 5, "stone")
    for i in range(14):
        g.cylinder(8 + i * 1.0, 3, 2.2, 0, 4, "stone") if False else None
    for x in range(4, 24):
        g.box(x, 0, 3, x + 1, 4, 4, "stone") if False else None
    g.chamfer_box(22, 0, 4, 27, 3, 8, "stone", corner=1)
    g.chamfer_box(2, 0, 3, 6, 3, 7, "stone.light", corner=1)
    g.chamfer_box(52, 0, 4, 58, 4, 9, "stone", corner=1)
    # toppled column lying along x at front
    for x in range(30, 33):
        pass
    g.box(16, 0, 1, 30, 2, 5, None)
    for x in range(16, 30):
        zc = 3
        g.cylinder(x + 0.5, zc, 2, 0, 0, "stone") if False else None
    lay = (g.X >= 16) & (g.X < 29) & (np.sqrt((g.Y + 0.5 - 2.0) ** 2 + (g.Z + 0.5 - 4.0) ** 2) < 2.4)
    g.fill(lay, "stone")
    g.paint(lay & (g.X % 5 == 0), "stone.shade")
    # paint stone: ashlar on the platform and wall
    st = g.is_("stone") | g.is_("stone.light")
    ashlar(g, g.is_("stone") & (g.Z >= 10) & (g.Y < 6), course=2, lens=(6, 8, 5), seed=21, joint_chance=0.4)
    ashlar(g, g.is_("stone") & (g.Z >= D - 5), course=3, lens=(5, 6, 4), seed=22, joint_chance=0.4)
    # moss everywhere low, ivy on the wall, flowers on the steps
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y < 10), role="grass", chance=0.22, seed=11)
    moss(g, g.is_any("stone", "stone.light", "stone.shade") & (g.Y >= 10) & (g.Y < 24), role="leaf", chance=0.05, seed=12)
    for x in range(5, 29, 3):
        if H(g, np.array([x]), np.array([0]), 0, 44)[0] < 0.55:
            ln = 4 + int(H(g, np.array([x]), np.array([0]), 1, 45)[0] * 8)
            for y in range(6 + wall_h[x] + 5, 6 + wall_h[x] + 5 - ln, -1):
                if 0 <= y < Hh and g.data[x, y, D - 5]:
                    g.set(x, y, D - 5, "leaf" if (x + y) % 3 else "leaf.shade")
    top = g.exposed_top() & g.is_any("stone", "stone.light") & (g.Y >= 5)
    r = H(g, g.X, g.Z, 0, 46)
    g.paint(top & (r < 0.18), "grass")
    g.paint(top & (r > 0.97), "flower_a")
    g.paint(top & (r < 0.012), "flower_b")
