"""O_KiteTower_A / B: a stone lookout tower with a timber gallery and a tall mast flying a big diamond kite with a ribbon
tail (A: orange/cream/green kite, B: pink/cream/blue). 12 x 12 x 28 studs. Door and a lit window on the front (-Z).
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_KiteTower",
    "category": "building",
    "tags": ["tower", "landmark", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": (28, 62, 24),
    "budget": 3000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    cx, cz = 12, 12
    g.chamfer_box(cx - 10, 0, cz - 10, cx + 10, 3, cz + 10, "stone", corner=3)
    for y in range(3, 32):
        hw = 8 - ((y - 3) * 2) // 29
        g.chamfer_box(cx - hw, y, cz - hw, cx + hw, y + 1, cz + hw, "stone", corner=3)
    # gallery
    g.chamfer_box(cx - 10, 32, cz - 10, cx + 10, 34, cz + 10, "wood", corner=3)
    for i in range(20):
        a = np.radians(i * 18)
        x = int(round(cx + 9.5 * np.cos(a) - 0.5)); z = int(round(cz + 9.5 * np.sin(a) - 0.5))
        g.box(x, 34, z, x + 1, 37, z + 1, "wood")
    for i in range(40):
        a = np.radians(i * 9)
        x = int(round(cx + 9.5 * np.cos(a) - 0.5)); z = int(round(cz + 9.5 * np.sin(a) - 0.5))
        g.set(x, 37, z, "wood.light")
    # cabin with pitched cap, mast through
    g.chamfer_box(cx - 5, 34, cz - 5, cx + 5, 42, cz + 5, "wood", corner=2)
    for i in range(6):
        hw = 7 - i
        g.chamfer_box(cx - hw, 42 + i, cz - hw, cx + hw, 43 + i, cz + hw, "roof", corner=1)
    g.box(cx - 1, 46, cz - 1, cx + 1, 62, cz + 1, "bark")
    g.box(cx - 2, 60, cz - 2, cx + 2, 61, cz + 2, "gold")
    # kite: diamond on the mast, in the XY plane, 1 voxel thick, beside the mast on the +X side... centred on x
    kx, ky = cx, 49
    # kite sits in front of the mast (z = cz - 3), width 18, height 24 at y 38.. but the grid is only 62 tall: use 11 x 14
    for y in range(40, 62):
        hw = int(round(8.5 * (1 - abs(y + 0.5 - 51) / 11.0)))
        for x in range(cx - hw, cx + hw):
            q = (x < cx) == (y > 51)
            g.set(x, y, cz - 3, ("flower_b" if q else "trim") if B else ("flower_a" if q else "trim"))
    # cross spars
    for y in range(40, 62):
        g.set(cx, y, cz - 4, "wood")
    for x in range(cx - 8, cx + 8):
        g.set(x, 51, cz - 4, "wood")
    # tail: ribbon with bows running down to the gallery on the left
    for i in range(10):
        g.set(cx - 2 - (i % 3), 39 - i // 2 * 0 - (i // 3), cz - 3, "accent" if i % 2 else "flower_b") if False else None
    for i in range(9):
        g.set(cx + (1 if i % 2 else -1), 39 - i, cz - 3, "accent" if i % 3 else "flower_a")
    for i in (2, 5, 8):
        g.box(cx - 2, 39 - i, cz - 3, cx + 3, 40 - i, cz - 2, "accent") if False else None
    # door and window (front -Z)
    g.box(cx - 3, 3, cz - 9, cx + 3, 12, cz - 7, None)
    g.box(cx - 3, 3, cz - 7, cx + 3, 11, cz - 6, "bark")
    g.chamfer_box(cx - 2, 11, cz - 7, cx + 2, 12, cz - 6, "bark", corner=1)
    g.box(cx - 2, 18, cz - 8, cx + 2, 24, cz - 6, None)
    g.box(cx - 2, 18, cz - 6, cx + 2, 24, cz - 5, "window")
    g.box(cx - 3, 24, cz - 8, cx + 3, 25, cz - 6, "wood") if False else None
    # paint
    s = g.is_("stone")
    ashlar(g, s, course=3, lens=(5, 6, 4), seed=12, joint_chance=0.4)
    g.paint(s & (g.Y < 3), "stone.shade")
    g.paint(g.is_("wood") & (g.Y >= 34) & (g.Y < 42), "wood")
    boards_y(g, g.is_("wood") & (g.Y >= 34) & (g.Y < 42), width=2, seed=3, grain=0.05)
    g.paint(g.is_("roof") & (g.Y % 2 == 0), "roof.light")
    g.paint(region(g, cx - 2, 36, cz - 5, cx + 2, 41, cz - 4) & g.is_("wood"), "window")
    lantern(g, cx + 4, 8, cz - 9, size=2)
    moss(g, s & (g.Y < 8), role="grass", chance=0.2, seed=6)
