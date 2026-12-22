"""M_PortalMeadow: Puffmeadow's hub portal, 24 x 29 x 6 studs: old stone grown over with leaves, and a sunflower on the crown
that opens as you come. Players arrive from +Z. Parts: Body (with the pane), PetalA and PetalB (two rings), Heart, Vine (two)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PortalMeadow", PORTAL, ["Body", "PetalA", "PetalB", "Heart", "Vine"], budget=3600, palettes=["meadow_a"])
MACHINE = {
    "kind": "PortalMeadow", "radius": 150, "cost": 2, "palette": "meadow_a",
    "parts": [{"n": "Body"}, {"n": "PetalB", "j": (24, 47, 9)}, {"n": "PetalA", "j": (24, 47, 10)}, {"n": "Heart", "j": (24, 47, 11)},
              {"n": "Vine", "i": 1, "j": (15, 36, 9)}, {"n": "Vine", "i": 2, "j": (33, 36, 9), "at": [9, 0, 0, 0]}],
    "spots": {"crown": (24, 47, 12)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        for x0 in (0, 34):                                                # pillars: big soft blocks, wider at the foot
            g.chamfer_box(x0, 0, 0, x0 + 14, 5, 12, "stone.shade", corner=2)
            g.chamfer_box(x0 + 1, 5, 1, x0 + 13, 33, 11, "stone", corner=2)
            for y, r in ((9, "stone.light"), (10, "stone.light"), (17, "stone.shade"), (24, "stone.light"), (25, "stone.light")):
                g.paint(R(g, x0, y, 0, x0 + 14, y + 1, 12) & g.is_("stone") & ((g.X + g.Z + y) % 9 < 5), r)
            g.chamfer_box(x0, 31, 0, x0 + 14, 34, 12, "stone.light", corner=1)
        arch = (np.hypot((g.X + 0.5 - 24) / 23.0, np.maximum(g.Y + 0.5 - 34, 0) / 19.0) <= 1) & (g.Y >= 34) & (g.Z >= 1) & (g.Z < 9)
        g.fill(arch, "stone")
        ang = np.degrees(np.arctan2(g.Y + 0.5 - 34, g.X + 0.5 - 24))
        g.paint(arch & ((ang // 15).astype(int) % 2 == 0), "stone.light")
        g.fill(opening(g), None)
        g.box(14, 0, 0, 34, 2, 12, "path")
        # leaves pour over the crown and down the shoulders
        for x, y, r in ((6, 46, 6.0), (13, 52, 5.5), (42, 46, 6.0), (35, 52, 5.5), (24, 55, 6.0)):
            m = ball(g, x, y, 5, r, 0.7) & (g.Y < 58)
            g.fill(m & ~opening(g, 1), "leaf")
        for x0, y, h in ((1, 33, 12), (4, 33, 7), (10, 33, 9), (36, 33, 8), (41, 33, 13), (45, 33, 6)):
            for z in (0, 11):
                g.box(x0, y - h, z, x0 + 2, y + 1, z + 1, "leaf.light" if x0 % 2 else "leaf")
        for x, z, role in ((4, 1, "accent"), (9, 10, "accent2"), (39, 10, "accent"), (44, 1, "accent2"), (3, 10, "flower_b"), (44, 10, "flower_b")):
            g.box(x, 5, z, x + 2, 8, z + 1, "leaf")
            g.box(x - 1, 8, z, x + 3, 10, z + 1, role)
        lit(g, "leaf")
        pane(g)
    elif v == "PetalA" or v == "PetalB":
        a = v == "PetalA"
        dx, dy = g.X + 0.5 - 24, g.Y + 0.5 - 47
        ang, d = np.arctan2(dy, dx) + (0 if a else np.pi / 8), np.hypot(dx, dy)
        tip = (6.6 if a else 8.4) * (0.62 + 0.38 * np.abs(np.cos(ang * 4)) ** 0.7)
        z0 = 10 if a else 9
        m = (d <= tip) & (d > 1.5) & (g.Z >= z0) & (g.Z < z0 + 1)
        g.fill(m, "gold" if a else "orange")
        g.paint(m & (d < 4.4), "gold.shade" if a else "orange.shade")
    elif v == "Heart":
        g.fill(disc(g, "z", 24, 47, 4.0, 10, 12), "bark")
        g.fill(disc(g, "z", 24, 47, 2.4, 11, 12), "bark.light")
        for x, y in ((22, 46), (25, 46), (22, 48), (25, 48)):
            g.box(x, y, 11, x + 1, y + 1, 12, "gold")
    else:
        for k, (x, w) in enumerate(((14, 2), (15, 2), (14, 3), (15, 2), (14, 2), (15, 1))):
            g.box(x, 34 - k * 2, 10, x + w, 36 - k * 2, 12, "leaf" if k % 2 else "leaf.light")
        g.box(14, 22, 9, 17, 24, 12, "accent")
        g.box(15, 22, 11, 16, 23, 12, "gold")
