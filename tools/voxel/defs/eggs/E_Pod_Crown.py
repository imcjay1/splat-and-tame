"""Crown Pod (Meadow 20): a pearl egg in the heart of a flower. The petals shut, the crown sinks on to its head, and the
bloom flings it back into the air."""
from _eggkit import *

META = meta(["Low", "Up", "Petal", "Crown"], budget=2400)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9.5, H=24, seam=13, bite=2, teeth=8)
    m = E.cut(part)
    if m.any():
        E.lit(m, "snow", "trim.light", "flower_a.light", hi=0.72, lo=0.2)
        # gold lattice round the middle: two crossing zigzags
        f = (E.a / (2 * math.pi) * 8) % 1.0
        tri = np.abs(f * 2 - 1) * 6
        for sgn in (1, -1):
            line = np.abs((g.Y - 10) - (tri - 3) * sgn) < 0.75
            g.paint(m & E.surface & line, "gold")
        g.paint(m & (g.Y >= 5) & (g.Y < 6), "gold.shade")
        g.paint(m & (g.Y >= 15) & (g.Y < 16), "gold.shade")
        for k in range(8):
            g.paint(m & E.spot(k * 45 + 22.5, 10.5, 1.3), "berry" if k % 2 else "grass.light")
        E.inside(part)
    if part == "Petal":
        # one petal, built at the front; the game puts six round the egg
        for y in range(0, 15):
            out = 8 + round(4.2 * math.sin(min(1, y / 13) * math.pi * 0.62))
            half = (2, 3, 3, 4, 4, 5, 5, 5, 5, 5, 4, 4, 3, 2, 1)[y]
            z = 20 - out - 1
            g.box(20 - half, y, z, 20 + half, y + 1, z + 2, "flower_a")
            g.box(20 - half, y, z, 20 - half + 1, y + 1, z + 2, "flower_a.light")
            g.box(20 + half - 1, y, z, 20 + half, y + 1, z + 2, "flower_a.light")
            if 1 < y < 11:
                g.box(19, y, z, 21, y + 1, z + 1, "flower_a.shade")
        g.paint(g.solid & (g.Y > 11), "flower_a.light")
        g.box(18, 0, 10, 22, 2, 13, "leaf")
    if part == "Crown":
        ring(g, 20, 20, 5, 7, 26, 29, "gold")
        ring(g, 20, 20, 5, 7.5, 26, 27, "gold.shade")
        for k in range(6):
            a = math.radians(k * 60)
            x, z = 20 + math.sin(a) * 6, 20 - math.cos(a) * 6
            x0, z0 = round(x) - 1, round(z) - 1
            g.box(x0, 29, z0, x0 + 2, 32, z0 + 2, "gold")
            g.box(x0, 32, z0, x0 + 2, 33 if k % 2 else 34, z0 + 2, "gold.light" if k % 2 else "berry")
            g.box(round(20 + math.sin(a) * 7) - 1, 27, round(20 - math.cos(a) * 7) - 1, round(20 + math.sin(a) * 7) + 1, 29, round(20 - math.cos(a) * 7) + 1, "grass.light" if k % 2 else "sky")
