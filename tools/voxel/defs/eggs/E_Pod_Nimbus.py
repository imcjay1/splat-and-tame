"""Nimbus Pod (Storm 15): a sleepy cloud egg with small wings. It flaps itself up off its bed, turns once under its halo,
and sinks back down."""
from _eggkit import *

META = meta(["Low", "Up", "Halo", "WingL", "WingR", "Bed", "Puff"], budget=1700)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8.5, H=21, teeth=5, belly=0.38, tip=0.66)
    m = E.cut(part)
    if m.any():
        E.lit(m, "sky.light", "ice.light", "sky", hi=0.7, lo=0.34)
        for a0, y0 in ((0, 11), (120, 12), (240, 11)):  # curls
            for da, dy in ((-14, 0), (-7, 1.4), (0, 1.8), (8, 1.4), (13, 0), (9, -1.4), (2, -1.4)):
                g.paint(m & E.spot(a0 + da * 1.7, y0 + dy * 1.6, 1.3), "cloud.light")
        E.inside(part)
    if part == "Halo":
        ring(g, 20, 20, 5.4, 7.4, 26, 28, "gold")
        ring(g, 20, 20, 5.9, 6.9, 26, 28, "glow")
        g.paint(g.is_("gold") & (g.Y == 26), "gold.shade")
    if part in ("WingL", "WingR"):
        sg = 1 if part == "WingR" else -1
        for (l, y, h) in ((8, 14, 3), (11, 11, 3), (7, 8, 3)):
            for i in range(l):
                x = 28 + i if sg > 0 else 11 - i
                g.box(x, y + (i // 3), 20, x + 1, y + h + (i // 3), 22, "cloud.light" if i < l - 2 else "gold.light")
        x0 = 27 if sg > 0 else 11
        g.box(x0, 8, 19, x0 + 2, 17, 23, "cloud")
    if part == "Bed":
        for k in range(7):
            a = math.radians(k * 360 / 7 + 26)
            r = 3.2 + 0.6 * ((k * 5) % 3 - 1)
            ball(g, 20 + math.sin(a) * 9.4, 1.0, 20 - math.cos(a) * 9.4, r, "cloud.light")
        disc(g, 20, 20, 9, 0, 2, "cloud.light")
        g.fill((np.sqrt((g.X + .5 - 20) ** 2 + (g.Z + .5 - 20) ** 2) < 5) & (g.Y > 0), None)
        g.paint(g.solid & (g.Y < 1), "cloud.shade")
    if part == "Puff":
        ball(g, 20, 14, 6, 2.6, "cloud.light")
        ball(g, 23, 13.5, 6.5, 2.0, "cloud")
        ball(g, 17.5, 13.5, 6.5, 1.8, "cloud")
