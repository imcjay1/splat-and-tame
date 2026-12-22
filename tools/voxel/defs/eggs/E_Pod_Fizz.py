"""Fizz Pod (Candy 15): a shaken bottle of pop. Bubbles climb, the cap rattles, foam throws it up and it lands again."""
from _eggkit import *

META = meta(["Low", "Up", "Cap", "Foam", "Bubble"], budget=1700)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=20, belly=0.38, tip=0.62, seam=13, bite=0)
    if part in ("Low", "Up"):
        m = E.cut(part)
        if part == "Up":  # a glass neck for the cap to sit on
            nk = disc(g, 20, 20, 4.4, 16, 21, "orange.light")
            g.paint(nk & (g.Y >= 19), "cloth2")
            g.fill((E.r < 2.6) & (g.Y >= 14), None)
        m = g.solid
        wave = 14 + np.round(1.2 * np.sin(E.a * 4))
        g.paint(m & (g.Y < 21), "orange.light")
        g.paint(m & (g.Y < wave), "orange")
        g.paint(m & (g.Y < 3), "orange.shade")
        lab = m & (g.Y >= 6) & (g.Y < 12)
        g.paint(lab, "trim.light")
        g.paint(m & ((g.Y == 6) | (g.Y == 11)), "accent2.shade")
        for k in range(4):  # a splat badge each side
            for da, dy, r in ((0, 9, 1.9), (9, 8, 1.0), (-9, 10, 1.0), (-8, 7.6, 0.9), (10, 10.2, 0.9)):
                g.paint(lab & E.spot(k * 90 + da, dy, r), "berry")
        for a, y in ((30, 13), (70, 4), (-50, 4), (120, 13), (200, 4), (-110, 13), (-20, 4)):
            g.paint(m & E.spot(a, y, 0.9), "cloth2.light")
        E.inside(part)
    if part == "Cap":
        disc(g, 20, 20, 5.2, 21, 24, "berry")
        f = np.floor(np.arctan2(g.X + .5 - 20, g.Z + .5 - 20) / (2 * math.pi) * 20).astype(int) % 2
        g.fill(((g.X + .5 - 20) ** 2 + (g.Z + .5 - 20) ** 2 <= 6.3 ** 2) & (g.Y >= 21) & (g.Y < 23) & (f == 0), "berry")
        g.paint(g.solid & (g.Y == 21), "berry.shade")
        disc(g, 20, 20, 3.8, 23, 24, "berry.light")
        disc(g, 20, 20, 2.2, 23, 24, "trim.light")
    if part == "Foam":
        for y in range(18, 34):
            r = 2.6 + (0.9 if (y // 3) % 2 else 0) + (1.2 if y > 29 else 0)
            disc(g, 20, 20, r, y, y + 1, "snow.light" if (y // 3) % 2 else "snow")
        for x, y, z in ((23, 24, 19), (15, 27, 20), (19, 21, 23), (20, 30, 15)):
            g.box(x, y, z, x + 2, y + 2, z + 2, "cloth2.light")
    if part == "Bubble":
        ball(g, 20, 4, 8, 2.1, "ice.light")
        g.box(18, 5, 6, 19, 6, 7, "snow.light")
        g.paint(g.solid & (g.Y < 3), "ice")
