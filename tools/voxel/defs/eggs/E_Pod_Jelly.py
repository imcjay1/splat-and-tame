"""Jelly Pod (Candy 10): a see-through jelly mould that never quite stops wobbling, with a gummy bear swimming inside."""
from _eggkit import *

META = meta(["Low", "Up", "Bear"], budget=1900)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=20, belly=0.34, tip=0.5, seam=11, bite=0)
    flute = (np.cos(E.a * 8) < -0.25) & (g.Y > 1) & (g.Y < 15)
    if part in ("Low", "Up"):
        m = E.cut(part) & ~(flute & (E.rr > E.prof - 0.9))
        g.fill(E.shell & ~m, None)
        g.paint(m, "jelly")
        g.paint(m & (g.Y < 2), "jelly.shade")
        g.paint(m & (g.Y >= 14), "jelly.light")
        g.paint(m & (g.Y >= 10) & (g.Y < 12), "jelly.light")
    if part == "Up":
        # whipped cream and a cherry
        disc(g, 20, 20, 5.5, 18, 20, "snow")
        disc(g, 20, 20, 4.2, 20, 22, "snow.light")
        disc(g, 20, 20, 2.6, 22, 23, "snow")
        for k in range(6):
            a = math.radians(k * 60 + 15)
            g.box(round(20 + math.sin(a) * 5) - 1, 17, round(20 - math.cos(a) * 5) - 1, round(20 + math.sin(a) * 5) + 1, 19, round(20 - math.cos(a) * 5) + 1, "snow")
        g.box(18, 23, 18, 22, 27, 22, "berry")
        g.box(18, 26, 18, 21, 27, 21, "berry.light")
        g.box(20, 27, 20, 21, 30, 21, "leaf")
        g.box(21, 29, 20, 23, 30, 21, "leaf")
    if part == "Bear":
        cl, li = "jelly_lime", "jelly_lime.light"
        g.box(17, 4, 18, 23, 10, 22, cl)          # body
        g.box(18, 5, 17, 22, 9, 18, li)           # belly
        g.box(17, 10, 18, 23, 14, 22, cl)         # head
        g.box(16, 13, 19, 18, 16, 21, cl)         # ears
        g.box(22, 13, 19, 24, 16, 21, cl)
        g.box(18, 11, 17, 19, 13, 18, "ink")      # eyes
        g.box(21, 11, 17, 22, 13, 18, "ink")
        g.box(19, 10, 17, 21, 11, 18, li)
        g.box(15, 7, 17, 17, 9, 19, cl)           # paws
        g.box(23, 7, 17, 25, 9, 19, cl)
        g.box(17, 3, 17, 19, 5, 19, cl)
        g.box(21, 3, 17, 23, 5, 19, cl)
