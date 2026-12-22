"""Orchard Pod (Meadow 10): a tree in the shape of an egg. Bark below, leaves above, one apple always about to drop,
and a worm who lives in the knot-hole."""
from _eggkit import *

META = meta(["Low", "Up", "Apple", "Worm"], budget=2000)


def apple(g, cx, cy, cz, s=2):
    g.box(cx - s, cy - s, cz - s, cx + s, cy + s, cz + s, "berry")
    g.box(cx - s, cy + s - 1, cz - s, cx + s - 1, cy + s, cz + s - 1, "berry.light")
    g.box(cx - s, cy - s, cz - s, cx + s, cy - s + 1, cz + s, "berry.shade")
    g.box(cx - 1, cy + s, cz - 1, cx, cy + s + 2, cz, "bark")
    g.box(cx, cy + s, cz - 1, cx + 2, cy + s + 1, cz + 1, "leaf.light")


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=22, seam=11, bite=3, teeth=6, course=2)
    m = E.cut(part)
    if part == "Low":
        E.lit(m, "bark.light", None, None)
        st = E.sector(18)
        g.paint(m & (st % 3 == 0), "bark")
        g.paint(m & (g.Y < 2), "bark.shade")
        for a in (20, 95, 170, 250, 320):  # root toes
            r = math.radians(a)
            x, z = 20 + math.sin(r) * 8, 20 - math.cos(r) * 8
            g.box(round(x) - 2, 0, round(z) - 2, round(x) + 2, 2, round(z) + 2, "bark")
        hole = E.spot(-38, 7, 2.9)
        g.paint(m & hole, "wood.light")
        g.fill(m & E.spot(-38, 7, 1.9) & (E.r > 6.2), None)
        g.paint(g.solid & E.spot(-38, 7, 2.0), "ink.shade")
        E.inside(part)
    if part == "Up":
        g.paint(m, "leaf")
        inner = E.rr <= np.where(E.prof > 2, E.prof - 2, 0)
        for a, y, r in ((0, 14, 5), (50, 13, 4.5), (100, 14, 5), (150, 13, 4.5), (200, 14, 5), (255, 13, 4.7), (308, 14, 5), (25, 18, 4.5), (145, 18, 4.6), (265, 18, 4.5), (0, 21, 3.6)):
            t = math.radians(a)
            d = 6.4 if y < 16 else (4 if y < 20 else 0)
            b = ((E.x - math.sin(t) * d) ** 2 + (g.Y + 0.5 - y) ** 2 + (E.z + math.cos(t) * d) ** 2 <= r * r) & E.up & ~(inner & (g.Y < 18))
            g.fill(b, "leaf")
            g.paint(b & (g.Y + 0.5 > y + r * 0.45), "leaf.light")
        g.paint(g.solid & (g.Y < 12), "leaf.shade")
        for a, y in ((75, 14), (190, 15), (285, 17)):
            t = math.radians(a)
            apple(g, round(20 + math.sin(t) * 10.4), y, round(20 - math.cos(t) * 10.4))
        E.inside(part)
    if part == "Apple":
        apple(g, 25, 12, 9, 2)
    if part == "Worm":
        # rests just inside the knot-hole, facing out along its own line (-38 degrees)
        g.box(14, 6, 12, 17, 9, 17, "jelly_lime")
        g.box(14, 8, 12, 17, 9, 17, "jelly_lime.light")
        g.box(14, 7, 12, 15, 8, 13, "ink")
        g.box(16, 7, 12, 17, 8, 13, "ink")
