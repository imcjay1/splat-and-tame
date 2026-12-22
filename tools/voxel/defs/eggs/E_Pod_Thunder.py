"""Thunder Pod (Storm 20): the thunder drummer. A ring of drums stands behind the horned egg; a roll runs round it, faster
and faster, until every drum and both bolts go off at once."""
from _eggkit import *

META = meta(["Low", "Up", "Hoop", "Drum", "Bolt"], budget=2600)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9.5, H=24, seam=13, bite=2, teeth=6)
    m = E.cut(part)
    if m.any():
        E.lit(m, "flower_b.dark", "flower_b.shade", "ink.light", hi=0.66, lo=0.2)
        for y in (4, 17):
            b = (E.r <= E.prof + 0.9) & (E.r > E.prof - 1.2) & (g.Y >= y) & (g.Y < y + 2) & (E.up if part == "Up" else ~E.up)
            g.fill(b, "gold")
            g.paint(b & (g.Y == y), "gold.shade")
        f = np.abs(((E.a / (2 * math.pi) * 8)) % 1.0 - 0.5)
        g.paint(m & E.surface & (f < 0.07) & (g.Y > 5) & (g.Y < 17), "cloth2.shade")
        E.inside(part)
    if part == "Low":
        # the badge: a neon bolt on a dark shield
        z = 20 - 10
        g.box(16, 6, z, 24, 14, z + 3, "ink")
        g.box(17, 5, z, 23, 6, z + 3, "ink")
        for x0, x1, y in ((20, 23, 13), (19, 22, 12), (18, 21, 11), (18, 23, 10), (20, 22, 9), (19, 21, 8), (18, 20, 7), (18, 19, 6)):
            g.box(x0, y, z - 1, x1, y + 1, z, "glow")
        g.fill((E.rr < E.prof - 2) & (g.Y > 1), None)
    if part == "Up":
        for sg in (1, -1):  # horns
            for i in range(9):
                w = 2 if i < 5 else (1.5 if i < 7 else 1)
                x = 20 + sg * (5 + i * 0.9 - max(0, i - 5) * 0.6)
                y = 18 + i * 1.3 if i < 4 else 18 + 3 * 1.3 + (i - 3) * 1.7
                g.box(int(round(x - w)), int(y), 18, int(round(x + w)), int(y) + 2, 22 if i < 6 else 21, "gold" if i % 3 else "gold.shade")
        g.box(18, 24, 18, 22, 26, 22, "gold")
        crystal(g, 20, 25, 20, 7, 2, "cloth2", light="cloth2.light", shade="gold.shade")
    if part == "Hoop":
        d = np.sqrt((g.X + .5 - 20) ** 2 + (g.Y + .5 - 18) ** 2)
        g.fill((d <= 14.2) & (d > 12.8) & (g.Z >= 29) & (g.Z < 31), "berry.shade")
        for k in range(12):
            t = math.radians(k * 30)
            x, y = 20 + math.sin(t) * 13.5, 18 + math.cos(t) * 13.5
            g.box(round(x) - 1, round(y) - 1, 29, round(x) + 1, round(y) + 1, 31, "gold.shade")
    if part == "Drum":
        # one drum at the top of the hoop, facing the front; the game hangs six round it
        d = np.sqrt((g.X + .5 - 20) ** 2 + (g.Y + .5 - 31.5) ** 2)
        g.fill((d <= 4.6) & (g.Z >= 27) & (g.Z < 32), "berry")
        g.fill((d <= 4.6) & (g.Z == 26), "gold")
        g.fill((d <= 3.6) & (g.Z == 26), "trim.light")
        g.fill((d <= 1.7) & (g.Z == 26), "ink")
        g.fill((d <= 4.6) & (g.Z == 32), "gold.shade")
    if part == "Bolt":
        for x0, x1, y in ((32, 36, 17), (31, 35, 16), (31, 34, 15), (30, 33, 14), (30, 36, 13), (32, 35, 12), (31, 34, 11), (31, 33, 10), (30, 32, 9), (30, 31, 8)):
            g.box(x0, y, 14, x1, y + 1, 16, "glow")
