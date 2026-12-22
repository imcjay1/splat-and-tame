"""Thunderhead podiums: a riveted boiler with lit vents; one wound with copper coils; a tower of lightning rods standing
in cloud."""
from _podkit import *

META = pmeta({"A": {"w": 24, "top": 12}, "B": {"w": 26, "top": 20}, "C": {"w": 40, "top": 28}}, budget=2600)


def rod(P, g, ang, r, y0, y1):
    x, z = P.post(ang, r, y0, y0 + 2, "metal.dark", 2)
    P.post(ang, r, y0 + 2, y1 - 3, "metal.light")
    for y in range(y0 + 4, y1 - 4, 5):
        P.post(ang, r, y, y + 1, "orange.shade", 2)
    g.box(x - 2, y1 - 3, z - 2, x + 2, y1, z + 2, "gold")
    g.box(x - 1, y1, z - 1, x + 1, y1 + 1, z + 1, "gold.light")


def build(g, ctx):
    v = ctx.params["variant"]
    P = Pod(g, g.W)
    if v == "A":
        P.disc(11.4, 0, 2, "scorch")
        m = P.disc(10, 2, 6, "metal")
        g.paint(m & (P.sector(16) % 4 == 0), "metal.shade")
        for k in range(8):
            x, z = P.at(k * 45, 10)
            g.fill((P.r <= 10.1) & (P.r > 8.8) & (np.abs(((P.a / (2 * math.pi) * 8) + .5) % 1 - .5) < 0.2) & (g.Y >= 3) & (g.Y < 5), "glow")
        m = P.disc(11.4, 6, 8, "metal.light")
        g.paint(m & (g.Y == 6), "metal.dark")
        for k in range(12):
            P.post(k * 30 + 15, 10.6, 6, 7, "gold.light")
        P.paint(7, 8)
    if v == "B":
        P.disc(12.4, 0, 3, "scorch")
        g.paint((P.r > 11) & (g.Y == 2) & g.solid, "metal.light")
        P.disc(9.6, 3, 8, "metal.dark")
        for y in (3, 6):  # copper windings
            g.fill((P.r <= 11) & (P.r > 9) & (g.Y >= y) & (g.Y < y + 2), "orange" if y == 6 else "orange.shade")
        m = P.disc(12, 8, 10, "metal.light")
        g.paint(m & (g.Y == 8), "metal.dark")
        P.paint(8.2, 10, seed=5)
        for k in range(4):
            rod(P, g, k * 90 + 45, 11, 3, 17)
            P.post(k * 90, 10.6, 4, 7, "glow")
    if v == "C":
        P.disc(18.2, 0, 2, "scorch")
        P.disc(16.2, 2, 4, "scorch.light")
        m = P.disc(12, 4, 9, "metal")
        g.paint(m & (P.sector(12) % 3 == 0), "metal.shade")
        for k in range(8):
            g.fill((P.r <= 12.2) & (P.r > 10.8) & (np.abs(((P.a / (2 * math.pi) * 8) + .5) % 1 - .5) < 0.14) & (g.Y >= 5) & (g.Y < 8), "glow")
        m = P.disc(15.4, 9, 12, "metal.light")
        g.paint(m & (g.Y == 9), "metal.dark")
        for k in range(9):  # cloud round its feet
            x, z = P.at(k * 40 + 10, 16.6)
            ball(g, x, 1.5, z, 3.4 + 0.6 * ((k * 5) % 3 - 1), "cloud_grey", "cloud_grey.light")
        P.chunk()
        g.paint((P.r <= 16) & (P.r > 14) & (g.Y == 11), "gold")
        for k in range(6):
            a = k * 60 + 30
            rod(P, g, a, 15.6, 4, 17 if k in (0, 5) else 25)
        P.paint(9, 12, seed=8, runs=())
