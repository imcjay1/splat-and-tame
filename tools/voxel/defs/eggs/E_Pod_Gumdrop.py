"""Gumdrop Pod (Candy 5): a fat sugared gumdrop. A small one sits on its head and somersaults when the big one bounces."""
from _eggkit import *

META = meta(["Low", "Up", "Hat"])


def sugar(g, E, m, role, n, seed):
    rng = np.random.default_rng(seed)
    for _ in range(n):
        g.paint(m & E.spot(rng.uniform(-180, 180), rng.uniform(2, E.H - 2), 0.9), role)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=17, belly=0.24, tip=0.46, seam=8, bite=2, teeth=5)
    m = E.cut(part)
    if m.any():
        E.lit(m, "flower_b", "flower_b.light", "flower_b.shade", hi=0.72, lo=0.3)
        sugar(g, E, m, "snow.light", 34, 5)
        g.paint(m & (g.Y < 2), "snow")
        E.inside(part)
    if part == "Hat":
        H = Egg(g, R=5, H=9, belly=0.24, tip=0.46)
        sh = (H.rr <= np.roll(H.prof, 17, axis=1) + 0.18) & (np.roll(H.prof, 17, axis=1) > 0.4) & (g.Y >= 17)
        g.fill(sh, "orange")
        g.paint(sh & (g.Y > 22), "orange.light")
        g.paint(sh & (g.Y < 18), "snow")
        rng = np.random.default_rng(3)
        for _ in range(11):
            a, y = rng.uniform(-math.pi, math.pi), rng.uniform(18, 25)
            pr = float(H.prof[0, int(y - 17), 0])
            g.paint(sh & ((H.x - math.sin(a) * pr) ** 2 + (g.Y + .5 - y) ** 2 + (H.z + math.cos(a) * pr) ** 2 < 0.8), "snow.light")
