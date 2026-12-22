"""Quarry Pod (Crystal 15): cracked rock with ore in its seams and a railway round its waist. The ore cart laps it, and
the rock face drops open to be loaded."""
from _eggkit import *

META = meta(["Low", "Up", "Cart", "Face"], budget=2200)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=22, seam=11, bite=0, cut=0.6)
    face = (np.abs(E.x) < 4.1) & (E.z < 0) & (g.Y >= 13) & (g.Y < 19) & (E.rr > E.prof - 1.6)
    if part in ("Low", "Up"):
        m = E.cut(part)
        fac = (E.sector(7, 0.03) * 3 + g.Y // 4 * 2) % 5
        for i, role in enumerate(("cliff", "cliff.shade", "cliff", "cliff.light", "cliff.shade")):
            g.paint(m & (fac == i), role)
        g.paint(m & (g.Y < 2), "cliff.dark")
        # veins: a jagged line of ore climbing round the rock, with nuggets standing proud
        for ph, role, lit in ((0.0, "gold", "gold.light"), (0.5, "leaf_alt", "leaf_alt.light")):
            t = ((E.a / (2 * math.pi)) + ph) % 1.0
            line = 3 + t * 26 + np.where((t * 12 % 1) > .5, 1.5, -1.5)
            g.paint(m & (np.abs(g.Y - line) < 1.1), role)
        for a, y, role in ((60, 5, "gold.light"), (-70, 6, "leaf_alt.light"), (150, 16, "gold.light"), (-120, 16, "leaf_alt.light"), (95, 17, "gold"), (-20, 4, "gold")):
            t = math.radians(a)
            pr = float(E.prof[0, y, 0])
            x, z = round(20 + math.sin(t) * pr), round(20 - math.cos(t) * pr)
            g.box(x - 1, y - 1, z - 1, x + 1, y + 1, z + 1, role)
        if part == "Low":  # sleepers and two rails on a ledge
            ring(g, 20, 20, 8, 12.4, 7, 8, "wood")
            led = g.solid & (g.Y == 7) & (E.r > 8.4)
            g.paint(led & (E.sector(28) % 2 == 0), "wood.shade")
            ring(g, 20, 20, 9.1, 10, 8, 9, "metal.light")
            ring(g, 20, 20, 11.2, 12.2, 8, 9, "metal.light")
            for k in range(8):
                t = math.radians(k * 45 + 22.5)
                x, z = round(20 + math.sin(t) * 11), round(20 - math.cos(t) * 11)
                g.box(x - 1, 0, z - 1, x + 1, 7, z + 1, "wood.shade")
        else:
            g.fill(face, None)
            back = (np.abs(E.x) < 4.1) & (E.z < 0) & (g.Y >= 13) & (g.Y < 19) & (E.rr > E.prof - 3.2) & (E.rr <= E.prof - 1.6)
            g.fill(back, "flower_b.dark")
            for x, y, h in ((18, 14, 3), (21, 14, 4), (19, 17, 2)):
                z = 20 - int(E.prof[0, y, 0]) + 1
                g.box(x, y, z, x + 1, y + h - 1, z + 2, "glow")
                g.box(x + 1, y, z, x + 2, y + h - 2, z + 2, "flower_b.light")
        E.inside(part)
    if part == "Face":
        g.fill(face & (E.rr <= E.prof + 0.18), "cliff")
        m = g.solid
        g.paint(m & (g.Y > 16), "cliff.light")
        g.paint(m & (E.rr < E.prof - 0.6), "cliff.dark")
        g.box(18, 14, 0, 19, 16, 20, "gold") if False else None
        g.paint(m & (np.abs(E.x - 1.5) < 1.1) & (g.Y >= 15) & (g.Y < 17), "gold")
        g.box(16, 12, 11, 18, 14, 13, "metal")
        g.box(22, 12, 11, 24, 14, 13, "metal")
    if part == "Cart":
        g.box(17, 10, 6, 23, 14, 12, "metal")
        g.box(18, 12, 7, 22, 14, 11, None)
        g.box(17, 13, 6, 23, 14, 7, "metal.light")
        g.box(17, 13, 11, 23, 14, 12, "metal.light")
        g.box(17, 13, 6, 18, 14, 12, "metal.light")
        g.box(22, 13, 6, 23, 14, 12, "metal.light")
        g.box(18, 12, 7, 22, 14, 11, "gold")
        g.box(19, 14, 8, 21, 15, 10, "gold.light")
        g.box(18, 14, 9, 19, 15, 11, "leaf_alt.light")
        for x in (17, 21):
            for z in (6, 10):
                g.box(x, 9, z, x + 2, 11, z + 2, "wood.dark")
