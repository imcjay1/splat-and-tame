"""Sugarloaf Pod (Candy 20): the grandest cake there is. A candy-cane carousel gallops round it while the top tier
rises, turns, and juggles its cherry."""
from _eggkit import *

META = meta(["Low", "Up", "Canes", "Cherry", "Flame"], budget=2600)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=10, H=25, belly=0.36, tip=0.62, seam=15, bite=0)
    tier = np.where(g.Y < 8, 10.0, np.where(g.Y < 15, 9.0, np.where(g.Y < 21, 6.6, 4.4)))
    solid = (E.r <= tier + 0.18) & (g.Y < 24)
    hollow = (E.r <= tier - 2.4) & (g.Y >= 2) & (g.Y < 21)
    if part in ("Low", "Up"):
        half = (g.Y >= 15) if part == "Up" else (g.Y < 15)
        m = solid & ~hollow & half
        g.fill(m, "choc.light")
        g.paint(m & (g.Y >= 8) & (g.Y < 15), "flower_a.light")
        g.paint(m & (g.Y >= 15), "trim.light")
        g.paint(m & (g.Y >= 3) & (g.Y < 5), "choc")
        g.paint(m & (g.Y >= 21), "flower_b.light")
        outer = E.r > tier - 1.2
        n = 14
        f = (E.a / (2 * math.pi) * n) % 1.0
        L = np.take(np.random.default_rng(4).integers(1, 4, n), E.sector(n)) - np.where((f < .2) | (f > .8), 1, 0)
        for topy, role in ((8, "accent"), (15, "accent2"), (21, "jelly_blue")):
            g.paint(m & outer & (g.Y < topy) & (g.Y >= topy - 1 - L), role)
            g.paint(m & (g.Y == topy - 1), role)
        for k in range(8):  # piped pearls on the middle tier's foot
            a = math.radians(k * 45 + 22.5)
            if part == "Low":
                x, z = 20 + math.sin(a) * 9.4, 20 - math.cos(a) * 9.4
                g.box(round(x) - 1, 8, round(z) - 1, round(x) + 1, 10, round(z) + 1, "snow.light")
        if part == "Up":
            for k in range(4):  # candles on the shoulder of the top tier
                a = math.radians(k * 90 + 45)
                x, z = round(20 + math.sin(a) * 5.6), round(20 - math.cos(a) * 5.6)
                g.box(x - 1, 21, z - 1, x + 1, 25, z + 1, "jelly_blue.light")
                g.box(x - 1, 22, z - 1, x + 1, 23, z + 1, "accent")
        g.paint(m & (E.r < tier - 1.4) & (g.Y > 1) & (g.Y < 21), "ink.light")
    if part == "Canes":
        ring(g, 20, 20, 12, 14.5, 0, 2, "accent")
        ring(g, 20, 20, 12, 14.5, 2, 3, "gold")
        for k in range(6):
            a = math.radians(k * 60)
            x, z = 20 + math.sin(a) * 13.2, 20 - math.cos(a) * 13.2
            x0, z0 = round(x) - 1, round(z) - 1
            for y in range(3, 17):
                g.box(x0, y, z0, x0 + 2, y + 1, z0 + 2, "berry" if (y // 2) % 2 else "snow.light")
            # the crook, along the ring
            tx, tz = math.cos(a), math.sin(a)
            for i, y in ((1, 17), (2, 17), (3, 16), (3, 15)):
                g.box(round(x + tx * i * 1.3) - 1, y, round(z + tz * i * 1.3) - 1, round(x + tx * i * 1.3) + 1, y + 1, round(z + tz * i * 1.3) + 1, "berry" if i % 2 else "snow.light")
    if part == "Cherry":
        ball(g, 20, 27, 20, 3.3, "berry", "berry.light", "berry.shade")
        g.box(20, 30, 20, 21, 33, 21, "leaf")
        g.box(21, 32, 20, 24, 33, 22, "leaf.light")
    if part == "Flame":
        a = math.radians(45)
        x, z = round(20 + math.sin(a) * 5.6), round(20 - math.cos(a) * 5.6)
        g.box(x - 1, 25, z - 1, x + 1, 27, z + 1, "glow")
        g.set(x - 1, 27, z - 1, "glow")
