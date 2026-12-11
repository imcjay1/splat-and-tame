"""O_GliderPad_A: summit glider pad and kite, 16 x 16 studs. A square stone launch platform with a chevron arrow pointing
-Z (toward the drop), a low stepped lip, two lanterns and a timber frame at the back (+Z) holding a big diamond kite in
the island colours with a ribbon tail. Walkable: platform top is 2 studs (ground_y = 4 voxels). Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_GliderPad",
    "category": "prop",
    "tags": ["glider", "walkable"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 26, 32),
    "ground_y": 4,
    "budget": 2000,
    "variants": {"A": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    g.chamfer_box(0, 0, 0, W, 2, D, "stone", corner=3)
    g.chamfer_box(1, 2, 1, W - 1, 4, D - 1, "stone", corner=3)
    st = g.is_("stone")
    ashlar(g, st, course=2, lens=(5, 7, 6), seed=3, joint_chance=0.45)
    top = g.exposed_top() & st
    jn = cobbles(g, top, roles=("stone", "stone.light", "stone", "stone.shade"), cell=3, seed=3)
    g.paint(top & jn, "stone.shade")
    g.paint(st & (g.Y < 1), "stone.shade")
    # chevron arrows pointing to -Z on the platform top (trim), plus a border stripe in the accent colour
    for k in range(3):
        z = 18 - k * 5
        for i in range(7):
            for s in (-1, 1):
                g.paint(region(g, 16 + s * i - (1 if s < 0 else 0) - 0, 3, z + i // 1 * 0 + i, 17 + s * i - (1 if s < 0 else 0), 4, z + i + 1), "trim") if False else None
        for i in range(6):
            for xx in (15 - i, 16 + i):
                g.paint(region(g, xx, 3, z - 5 + i, xx + 1, 4, z - 4 + i + 1 - 1 + 1), "accent" if k % 2 == 0 else "trim")
    g.paint(region(g, 2, 3, 2, W - 2, 4, 3) | region(g, 2, 3, D - 3, W - 2, 4, D - 2), "accent.light")
    g.paint(region(g, 2, 3, 2, 3, 4, D - 2) | region(g, W - 3, 3, 2, W - 2, 4, D - 2), "accent.light")
    # lanterns on the front corners
    for x in (2, W - 5):
        g.box(x, 4, 2, x + 3, 6, 5, "stone.light")
        lantern(g, x, 7, 3, size=2)
    # kite frame at the back: two posts and a cross beam, kite flush to the beam
    for x in (6, W - 8):
        g.box(x, 4, D - 6, x + 2, 15, D - 3, "wood")
        g.box(x - 1, 14, D - 7, x + 3, 15, D - 2, "bark")
    boards_x(g, g.is_("wood") & (g.Z > D - 7), width=1, seed=4, grain=0.0)
    cx, cy, z0 = W // 2, 16, D - 5
    for x in range(W):
        for y in range(Hh):
            dx, dy = abs(x + 0.5 - cx), abs(y + 0.5 - cy)
            if dx / 9.0 + dy / 8.5 <= 1.0:
                quad = (x >= cx) ^ (y >= cy)
                g.set(x, y, z0, "accent" if quad else "trim")
                if dx / 9.0 + dy / 8.5 > 0.78:
                    g.set(x, y, z0, "accent.shade" if quad else "flower_a")
    # spars (a cross) in wood
    for i in range(int(9 * 2)):
        g.set(cx - 9 + i, cy, z0, "bark")
    for j in range(17):
        g.set(cx, cy - 8 + j, z0 if j != 0 else z0, "bark")
    g.set(cx - 1, cy, z0, "bark")
    # ribbon tail with bows
    for j, y in enumerate(range(cy - 9, 5, -1)):
        x = cx + int(round(1.6 * np.sin(j * 0.9)))
        g.set(x, y, z0, "path.shade")
        if j % 3 == 1:
            g.set(x - 1, y, z0, "flower_b")
            g.set(x + 1, y, z0, "flower_b")
