"""Meadow Pod (hub): a cream egg with grass splodges and a four-leaf clover on top that follows its ladybird about."""
from _eggkit import *

META = meta(["Low", "Up", "Sprout", "Bug"])


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20)
    m = E.cut(part)
    if m.any():
        E.lit(m, "trim", "trim.light", "trim.shade")
        for a, y, r in ((35, 6, 3.2), (-48, 12, 3.4), (110, 13, 3.6), (165, 6, 3.0), (-120, 7, 3.6), (60, 16, 2.4), (-170, 15, 2.8)):
            g.paint(m & E.spot(a, y, r), "grass")
            g.paint(m & E.spot(a, y + 0.8, r * 0.5), "grass.light")
        E.inside(part)
    if part == "Sprout":
        g.box(19, 19, 19, 21, 24, 21, "leaf")
        g.box(18, 19, 19, 22, 20, 21, "leaf.shade")
        for dx, dz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
            cx, cz = 20 + dx * 3, 20 + dz * 3
            g.box(cx - 2, 24, cz - 2, cx + 2, 26, cz + 2, "leaf.light")
            g.box(cx - 1 if dx > 0 else cx - 2, 26, cz - 1 if dz > 0 else cz - 2, cx + 2 if dx > 0 else cx + 1, 27, cz + 2 if dz > 0 else cz + 1, "grass.light")
            g.box(int(20 + dx * 5) - (0 if dx > 0 else 1), 24, int(20 + dz * 5) - (0 if dz > 0 else 1), int(20 + dx * 5) + (1 if dx > 0 else 0), 27, int(20 + dz * 5) + (1 if dz > 0 else 0), None)
        g.box(19, 26, 19, 21, 27, 21, "leaf")
    if part == "Bug":
        g.box(18, 9, 10, 22, 13, 12, "berry")
        g.box(18, 13, 10, 22, 14, 12, "ink")
        g.box(19, 9, 9, 21, 13, 10, "berry.light")
        g.box(18, 11, 9, 19, 12, 10, "ink")
        g.box(21, 9, 10, 22, 10, 11, "ink")
        g.box(18, 14, 11, 19, 15, 12, "ink")
        g.box(21, 14, 11, 22, 15, 12, "ink")
        g.box(19, 13, 10, 20, 14, 11, "window")
