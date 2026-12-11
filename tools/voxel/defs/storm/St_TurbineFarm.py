"""Wind turbine farm hero: three slate-based turbines of different heights (tall, mid, small) on one mossy slab with a service hut,
cabling between the bases and banded white towers with thick blades. No Neon except a small amber hub lamp. About 56 x 50 x 36
studs. Variants A yellow tips, B teal tips. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_TurbineFarm", "category": "building", "tags": ["exempt-span", "building", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (112, 108, 72), "budget": 8500,
    "variants": {"A": {"tip": "accent"}, "B": {"tip": "leaf_alt"}},
}


def unit(g, cx, cz, th, bl, tip):
    g.chamfer_box(cx - 8, 4, cz - 8, cx + 8, 8, cz + 8, "stone", corner=3)
    for y in range(8, th):
        t = (y - 8) / (th - 8)
        hw = int(round(7 - 2.5 * t))
        g.chamfer_box(cx - hw, y, cz - hw, cx + hw, y + 1, cz + hw, "snow" if (y // 9) % 2 == 0 else "trim", corner=max(2, hw // 2))
        if y % 9 == 8:
            g.chamfer_box(cx - hw - 1, y, cz - hw - 1, cx + hw + 1, y + 1, cz + hw + 1, "metal", corner=max(2, hw // 2))
    g.box(cx - 2, 8, cz - 8, cx + 2, 18, cz - 7, "roof.shade")
    g.chamfer_box(cx - 5, th, cz - 5, cx + 5, th + 8, cz + 8, "trim", corner=2)
    g.chamfer_box(cx - 4, th, cz - 10, cx + 4, th + 8, cz - 5, "gold", corner=2)
    g.box(cx - 1, th + 3, cz - 11, cx + 1, th + 5, cz - 10, "metal.light")
    for k in range(3):
        ang = 1.5708 + k * 2.0944
        c, s = np.cos(ang), np.sin(ang)
        for t in range(4, bl):
            u = t / bl
            w_ = max(4, int(round(9 - 5 * u)))
            x, y = int(round(cx + c * t)), int(round(th + 4 + s * t))
            g.chamfer_box(x - w_ // 2, y - w_ // 2, cz - 12, x - w_ // 2 + w_, y - w_ // 2 + w_, cz - 8,
                          tip if t > bl - 6 else ("snow" if (t // 4) % 2 else "trim"), corner=1)


def build(g, ctx):
    tip = ctx.params["tip"]
    g.chamfer_box(0, 0, 0, 112, 4, 72, "rock", corner=14)
    unit(g, 30, 44, 56, 34, tip)
    unit(g, 82, 36, 44, 26, tip)
    unit(g, 100, 58, 28, 16, tip)
    g.chamfer_box(52, 4, 14, 72, 16, 28, "stone", corner=2)                                   # service hut
    g.box(54, 16, 15, 70, 18, 27, "roof"); g.chamfer_box(50, 18, 12, 74, 20, 30, "roof.light", corner=1)
    g.box(58, 4, 13, 64, 12, 14, "window"); g.box(55, 8, 13, 57, 12, 14, "window")
    for (x0, z0, x1, z1) in ((38, 44, 52, 24), (72, 24, 80, 36), (72, 28, 100, 58)):          # cables
        n = max(abs(x1 - x0), abs(z1 - z0))
        for t in range(n):
            g.set(int(x0 + (x1 - x0) * t / n), 4, int(z0 + (z1 - z0) * t / n), "metal")
    g.box(61, 20, 20, 63, 28, 22, "metal"); g.box(61, 28, 20, 63, 30, 22, "glow")
    slate_skin(g, drip=1)
