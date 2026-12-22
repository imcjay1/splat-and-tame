"""Sugar Shelf podiums: a cupcake; a two-tier cake with pearls; a cake stand held up on candy canes."""
from _podkit import *

META = pmeta({"A": {"w": 24, "top": 12}, "B": {"w": 26, "top": 14}, "C": {"w": 38, "top": 20}}, budget=2600)
SPR = ("berry", "accent2.shade", "cloth2", "jelly_blue", "snow.light")


def sprinkles(P, g, r0, r1, y, n, seed):
    rng = np.random.default_rng(seed)
    for i in range(n):
        x, z = P.at(rng.uniform(0, 360), rng.uniform(r0, r1))
        xi, zi = int(x), int(z)
        d = rng.integers(0, 2)
        for q in (0, 1):
            px, pz = xi + (q if d else 0), zi + (0 if d else q)
            if 0 <= px < g.W and 0 <= pz < g.D and g.data[px, y - 1, pz] and not g.data[px, y, pz]:
                g.set(px, y, pz, SPR[i % 5])


def build(g, ctx):
    v = ctx.params["variant"]
    P = Pod(g, g.W)
    if v == "A":
        m = (P.r <= 8.6 + g.Y * 0.45) & (g.Y < 5)  # the paper case, pleated, wider at the top
        g.fill(m, "accent2")
        g.paint(m & (P.sector(22) % 2 == 0), "accent2.light")
        P.disc(11.2, 5, 8, "flower_a.light")
        P.drip(10.8, 8, 13, 4, "flower_a.light", 1, 3)
        g.paint(g.is_("flower_a.light") & (g.Y < 5), "flower_a")
        P.paint(7, 8)
        sprinkles(P, g, 8.4, 10.6, 8, 16, 3)
    if v == "B":
        m = P.disc(12.4, 0, 5, "choc.light")
        g.paint(m & (g.Y < 2), "choc")
        P.drip(12.0, 5, 16, 6, "trim.light", 0, 3)
        P.disc(12.4, 4, 5, "trim.light")
        m = P.disc(10.6, 5, 10, "cloth.light")
        g.paint(m & (g.Y == 6), "accent")
        P.drip(10.4, 10, 13, 9, "accent2", 1, 3)
        P.disc(11.2, 8, 10, "accent2")
        for k in range(12):
            P.post(k * 30 + 15, 11.4, 5, 7, "snow.light" if k % 2 else "accent.light")
        P.paint(8, 10, seed=4)
        sprinkles(P, g, 9.2, 10.8, 10, 12, 8)
    if v == "C":
        m = P.disc(18.6, 0, 2, "choc.light")
        P.disc(18.6, 1, 2, "gold")
        P.disc(17.4, 1, 3, "choc")
        m = P.disc(10.5, 3, 10, "cloth.light")
        g.paint(m & (P.sector(12) % 2 == 0), "flower_a.light")
        for k in range(8):
            a = k * 45 + 22.5
            for y in range(3, 10):
                P.post(a, 15, y, y + 1, "berry" if ((y + k) // 2) % 2 else "snow.light")
            P.post(a, 15, 2, 4, "gold")
        P.disc(17, 9, 12, "accent.light")
        P.drip(16.8, 12, 26, 5, "accent.light", 1, 4)
        g.paint(g.is_("accent.light") & (g.Y == 11), "accent")
        P.chunk()
        g.paint((P.r <= 17.8) & (P.r > 15.6) & (g.Y == 11), "gold.light")
        for k in range(12):
            P.post(k * 30 + 15, 16.2, 12, 14, ("snow.light", "accent2", "snow.light", "cloth2")[k % 4])
        P.paint(9, 12, seed=8, runs=())
