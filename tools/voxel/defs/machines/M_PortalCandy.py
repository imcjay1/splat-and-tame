"""M_PortalCandy: Sugar Shelf's hub portal, 24 x 29 x 6 studs: a layer cake with a music box inside. Two lollipops wind up,
let go, and the cherry hops. Players arrive from +Z. Parts: Body (with the pane), Lolli (two), Cherry."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_PortalCandy", PORTAL, ["Body", "Lolli", "Cherry"], budget=3200, palettes=["candy_a"])
MACHINE = {
    "kind": "PortalCandy", "radius": 150, "cost": 2, "palette": "candy_a",
    "parts": [{"n": "Body"}, {"n": "Lolli", "i": 1, "j": (8, 45, 6)}, {"n": "Lolli", "i": 2, "j": (40, 45, 6), "at": [16, 0, 0, 0]},
              {"n": "Cherry", "j": (24, 49, 9)}],
    "spots": {"crown": (24, 51, 10)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        for x0 in (0, 34):                                                # pillars: sponge, cream, sponge, cream
            for y0, y1, role, inset in ((0, 3, "choc", 0), (3, 10, "wood", 1), (10, 12, "trim", 0), (12, 20, "jelly", 1), (20, 22, "trim", 0),
                                        (22, 30, "wood", 1), (30, 34, "trim", 0)):
                g.chamfer_box(x0 + inset, y0, inset, x0 + 14 - inset, y1, 12 - inset, role, corner=2)
            for k in range(0, 14, 2):                                     # icing drips off each layer
                h = (3, 1, 4, 2, 3, 1, 2)[k // 2]
                for z in (0, 11):
                    g.box(x0 + k, 30 - h, z, x0 + k + 1, 30, z + 1, "trim")
                    g.box(x0 + k, 20 - max(1, h - 1), z, x0 + k + 1, 20, z + 1, "trim")
        arch = (np.hypot((g.X + 0.5 - 24) / 17.0, np.maximum(g.Y + 0.5 - 34, 0) / 17.5) <= 1) & (g.Y >= 34) & (g.Z >= 1) & (g.Z < 9)
        g.fill(arch, "jelly")
        inner = (np.hypot((g.X + 0.5 - 24) / 13.0, np.maximum(g.Y + 0.5 - 34, 0) / 14.8) <= 1) & arch
        g.paint(inner, "trim")
        g.paint(arch & (np.hypot(g.X + 0.5 - 24, g.Y + 0.5 - 50) < 5.4), "trim")  # a whipped-cream rosette behind the cherry
        g.fill(opening(g), None)
        for x, y, r in ((9, 41, "jelly_blue"), (12, 46, "jelly_lime"), (17, 49, "gold"), (30, 49, "jelly_blue"), (35, 45, "gold"), (38, 40, "jelly_lime"),
                        (15, 42, "berry"), (33, 41, "berry"), (24, 49, "jelly_lime")):
            for z in (0, 9):                                              # sprinkles
                if arch[min(47, x), min(57, y), 1]:
                    g.box(x, y, z, x + 2, y + 1, z + 1, r)
        g.box(14, 0, 0, 34, 2, 12, "wood.light")
        for x in (6, 40):                                                 # lollipop sticks
            g.box(x + 1, 34, 5, x + 3, 40, 7, "trim")
        g.chamfer_box(20, 47, 9, 28, 49, 12, "trim", corner=1)            # a cream ledge for the cherry, in front of the crown
        for x, z in ((4, 10), (43, 10)):
            g.fill(ball(g, x, 3, z, 3.2, 0.9), "jelly_lime")
        pane(g)
    elif v == "Lolli":
        dx, dy = g.X + 0.5 - 8, g.Y + 0.5 - 45
        d, a = np.hypot(dx, dy), np.arctan2(dy, dx)
        m = (d <= 7.2) & (g.Z >= 4) & (g.Z < 8)
        g.fill(m, "trim")
        sw = ((a / (2 * np.pi) * 4 + d / 7.0 * 0.9) % 1.0)
        g.paint(m & (sw < 0.5), "jelly")
        g.paint(m & (sw >= 0.5) & (sw < 0.68), "jelly_blue")
        g.paint(m & (d > 6.2), "berry")
    else:
        g.fill(ball(g, 24, 50.5, 9.5, 2.4), "berry")
        g.box(22, 51, 11, 24, 52, 12, "berry.light")
        g.box(24, 53, 9, 25, 54, 10, "leaf_alt")
