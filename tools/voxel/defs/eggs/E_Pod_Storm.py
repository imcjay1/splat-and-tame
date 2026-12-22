"""Storm Pod (hub, Storm 1): four armour plates held on by lightning. They drift off the dark egg, then a flash claps
them back."""
from _eggkit import *

META = meta(["Low", "Up", "Plate"], budget=1700)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=7.5, H=20, seam=10, bite=3, teeth=4)
    m = E.cut(part)
    if m.any():
        E.lit(m, "scorch", "scorch.light", "scorch.shade", hi=0.8, lo=0.12)
        t = (E.a / (2 * math.pi) * 4) % 1.0
        zig = np.abs((g.Y / 5.0) % 2 - 1) * 0.22 - 0.11
        g.paint(m & E.surface & (np.abs(t - 0.5 - zig) < 0.075) & (g.Y > 0) & (g.Y < 18), "glow")
        g.paint(m & E.surface & (np.abs(g.Y - 10 - np.abs((t * 4) % 2 - 1) * 2) < 0.9), "glow")
        E.inside(part)
    if part == "Up":
        crystal(g, 20, 18, 20, 7, 1.5, "cloth2", lean=(0.1, 0), light="cloth2.light", shade="gold.shade")
    if part == "Plate":
        # one quarter plate at the front; the game puts four round the egg
        P = Egg(g, R=9, H=20, belly=0.42)
        pl = (P.r <= P.prof + 0.5) & (P.r > P.prof - 1.3) & (np.abs(P.a) < math.radians(37)) & (g.Y >= 3) & (g.Y < 17)
        cut = (np.abs(P.x) > 3) & ((g.Y < 5) | (g.Y > 14))
        g.fill(pl & ~cut, "metal")
        g.paint(pl & (g.Y > 11), "metal.light")
        g.paint(pl & (g.Y < 6), "metal.shade")
        for y, x in ((14, 2), (13, 1), (12, 0), (11, -1), (10, -2), (10, -1), (10, 0), (10, 1), (9, 1), (8, 0), (7, -1), (6, -2)):  # a painted bolt
            g.paint(pl & (np.floor(P.x) == x) & (g.Y == y), "cloth2")
            g.paint(pl & (np.floor(P.x) == x - 1) & (g.Y == y), "cloth2")
        for x, y in ((-5, 7), (4, 7), (-5, 12), (4, 12)):
            g.paint(pl & (np.floor(P.x) == x) & (g.Y == y), "snow.shade")
