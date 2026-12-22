"""Frost Pod (Crystal 5): an egg wrapped up against the cold. It shivers until its cap of snow slides over its brow, then
shrugs it back."""
from _eggkit import *

META = meta(["Low", "Up", "Snowcap", "Scarf"])


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20, seam=11, bite=2, teeth=5)
    m = E.cut(part)
    if m.any():
        E.lit(m, "sky.light", "ice.light", "sky", hi=0.62, lo=0.2)
        for a, y in ((40, 4), (-60, 5), (150, 4), (-140, 14), (75, 14), (-15, 4)):  # frost ferns: small crosses
            for da, dy in ((0, 0), (8, 0), (-8, 0), (0, 1), (0, -1)):
                g.paint(m & E.spot(a + da, y + dy, 0.75), "ice.light")
        if part == "Low":  # the scarf goes round
            sc = (E.r <= E.prof + 1.2) & (E.r > E.prof - 1.2) & (g.Y >= 7) & (g.Y < 10)
            g.fill(sc, "berry")
            g.paint(sc & (E.sector(16) % 4 == 0), "trim.light")
            g.paint(sc & (g.Y == 7), "berry.shade")
        E.inside(part)
    if part == "Snowcap":
        n = 12
        L = np.take(np.random.default_rng(9).integers(0, 4, n), E.sector(n))
        cap = (E.r <= E.prof + 1.3) & (E.r > E.prof - 0.4) & (g.Y >= 17 - L) & (g.Y < 21)
        g.fill(cap, "snow")
        disc(g, 20, 20, 4.4, 19, 21, "snow.light")
        ball(g, 20, 22.5, 20, 2.6, "berry", "berry.light", "berry.shade")  # a bobble, so it is a hat
        g.paint(cap & (g.Y < 15), "snow.shade")
    if part == "Scarf":
        g.box(22, 7, 10, 26, 10, 12, "berry")
        for i in range(0, 7):
            g.box(23, 6 - i, 9, 26, 7 - i, 11, "trim.light" if i % 3 == 1 else "berry")
        g.box(23, -1 + 0, 9, 24, 1, 10, "berry.light")
