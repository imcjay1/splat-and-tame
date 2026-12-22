"""Glassreach podiums: cut stone under snow; the same with a crystal at each corner; a crown of spires."""
from _podkit import *

META = pmeta({"A": {"w": 24, "top": 16}, "B": {"w": 26, "top": 20}, "C": {"w": 40, "top": 28}}, budget=2600)


def spire(P, g, ang, r, y, h, w, violet, out=0.12):
    x, z = P.at(ang, r)
    a = math.radians(ang)
    crystal(g, x, y, z, h, w, "flower_b" if violet else "sky.light", lean=(math.sin(a) * out, -math.cos(a) * out),
            light="flower_b.light" if violet else "ice.light", shade="flower_b.shade" if violet else "sky")


def build(g, ctx):
    v = ctx.params["variant"]
    P = Pod(g, g.W)

    def block(r, y0, y1, a, b):
        m = P.disc(r, y0, y1, a, octo=True)
        g.paint(m & (P.sector(8, 0.0625) % 2 == 0), b)
        return m
    if v == "A":
        block(11.4, 0, 2, "stone.shade", "stone")
        block(9.6, 2, 6, "stone", "stone.light")
        block(11, 5, 7, "ice.shade", "ice")
        P.disc(11, 7, 8, "snow", octo=True)
        P.drip(10.6, 8, 14, 4, "snow", 0, 3, octo=True)
        P.paint(7, 8)
        for a, h, vi in ((62, 7, True), (74, 5, False), (205, 6, False), (293, 5, True), (306, 8, False)):
            spire(P, g, a, 10.2, 2, h, 1.5, vi)
    if v == "B":
        block(12.4, 0, 3, "stone.shade", "stone")
        block(10.4, 3, 8, "stone", "stone.light")
        g.paint((P.o < 10.6) & (P.o > 9) & (g.Y >= 5) & (g.Y < 7) & (np.abs(((P.a / (2 * math.pi) * 8) + .5) % 1 - .5) < 0.22), "ice.light")
        for k in range(8):
            P.post(k * 45, 9.8, 5, 7, "glow") if k % 2 == 0 else None
        block(12, 7, 9, "ice.shade", "ice")
        P.disc(12, 9, 10, "snow", octo=True)
        P.drip(11.6, 10, 16, 5, "snow", 0, 3, octo=True)
        P.paint(8.2, 10, seed=5)
        for k in range(4):
            a = k * 90 + 45
            spire(P, g, a, 11.4, 3, 13, 2, k % 2 == 0)
            spire(P, g, a + 14, 11.6, 3, 7, 1.5, k % 2 == 1, 0.2)
    if v == "C":
        block(18.8, 0, 2, "stone.shade", "stone")
        block(16.4, 2, 4, "stone", "stone.light")
        block(12.6, 4, 9, "ice.shade", "ice")
        block(15.4, 9, 11, "stone.light", "stone")
        P.disc(15.4, 11, 12, "snow", octo=True)
        P.drip(15, 12, 24, 7, "snow", 0, 3, octo=True)
        P.chunk()
        for k in range(6):  # upright, so each is a few clean faces
            ang = k * 60 + 30
            front = k in (0, 5)
            spire(P, g, ang, 17, 2, 11 if front else (23 if k % 2 else 18), 3, k % 2 == 0, 0)
        m = (P.o <= 13.4) & (P.o > 12) & (g.Y == 11)
        g.paint(m & g.is_("snow"), "snow.shade")
        for k in range(6):
            P.post(k * 60, 12.6, 5, 8, "glow")
        for ang, vi in ((44, True), (-44, False), (164, False), (196, True)):
            spire(P, g, ang, 17.2, 2, 8, 1.5, vi, 0.2)
        P.paint(9, 12, seed=8, runs=())
