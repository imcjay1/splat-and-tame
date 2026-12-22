"""The hub's podiums: an upturned paint tin with paint running down it, and the gold one on steps for the rare pod."""
from _podkit import *

META = pmeta({"Tin": {"w": 24, "top": 12}, "Star": {"w": 28, "top": 16}}, budget=2600)
RAINBOW = ("berry", "orange", "cloth2", "grass", "leaf_alt", "sky", "flower_b", "accent")


def build(g, ctx):
    v = ctx.params["variant"]
    P = Pod(g, g.W)
    if v == "Tin":
        P.disc(11, 0, 2, "metal.light")
        g.paint(g.solid & (g.Y == 0), "metal")
        m = P.disc(9.8, 2, 7, "trim.light")
        g.paint(m & (g.Y == 2), "metal")
        for k in range(4):  # a splat on the label
            for da, dy, r in ((0, 4.5, 1.7), (13, 3.6, 0.9), (-12, 5.4, 0.9), (11, 5.8, 0.8)):
                x, z = P.at(k * 90 + 45 + da, 9.6)
                g.paint(m & ((g.X + .5 - x) ** 2 + (g.Y + .5 - dy) ** 2 + (g.Z + .5 - z) ** 2 < r * r + .4), "window")
        P.disc(10.8, 6, 8, "metal.light")
        P.paint(9, 8, runs=((-32, 6), (-12, 4), (10, 7), (30, 3), (95, 5), (140, 6), (200, 4), (262, 6)))
        P.disc(9.6, 7, 8, "window")
        for sx in (-1, 1):  # handle ears
            x = P.c + sx * 11
            g.box(int(x) - 1, 3, int(P.c) - 1, int(x) + 1, 5, int(P.c) + 1, "metal.dark")
    if v == "Star":
        m = P.disc(13.4, 0, 2, "stone.light")
        g.paint(m & (P.sector(16) % 2 == 0), "stone")
        P.disc(12.4, 2, 4, "gold.shade")
        P.disc(12.4, 3, 4, "gold.light")
        P.disc(10.6, 4, 10, "gold")
        for k, role in enumerate(RAINBOW):  # eight runs of paint, one of each colour
            L = (5, 7, 4, 6, 8, 5, 7, 6)[k]
            for da in (-9, 0, 9):
                x, z = P.at(k * 45 + 22.5 + da, 10.8)
                xi, zi = int(round(x)) - 1, int(round(z)) - 1
                g.box(xi, 12 - L + (0 if da == 0 else 2), zi, xi + 2, 12, zi + 2, role)
        P.disc(11.8, 10, 12, "gold.light")
        for k, role in enumerate(RAINBOW):
            g.paint((P.r > 9.4) & (P.r <= 12.2) & (g.Y >= 10) & (g.Y < 12) & (P.sector(8) == k), role)
        P.disc(9.4, 11, 12, "gold.light")
        for k in range(8):
            P.post(k * 45, 11.6, 4, 7, "glow")
            P.post(k * 45, 11.6, 7, 8, "gold.light")
