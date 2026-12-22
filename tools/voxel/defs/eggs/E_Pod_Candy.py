"""Candy Pod (hub, Candy 1): a wrapped sweet. The twists at each end wind up, squeeze the egg, and let go."""
from _eggkit import *

META = meta(["Low", "Up", "WrapL", "WrapR"])


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20)
    m = E.cut(part)
    if m.any():
        s = np.floor(((E.a / (2 * math.pi)) + g.Y / 34.0) * 10).astype(int) % 2
        g.paint(m & (s == 0), "accent")
        g.paint(m & (s == 1), "cloth.light")
        g.paint(m & (s == 0) & (g.Y > 13), "accent.light")
        g.paint(m & (g.Y < 2), "accent.shade")
        E.inside(part)
    if part in ("WrapL", "WrapR"):
        side = 1 if part == "WrapR" else -1
        for i in range(0, 8):
            half = (2, 1.6, 2.4, 3.4, 4.4, 5.4, 6.2, 6.6)[i]
            x = 28 + i if side > 0 else 11 - i
            y, z = g.Y + 0.5 - 10, g.Z + 0.5 - 20
            rr = np.sqrt(y * y + z * z)
            a = np.arctan2(y, z) / (2 * math.pi)
            pleat = np.floor(a * 16 + 0.5).astype(int) % 2
            m2 = (g.X == x) & (rr <= half - np.where((i == 7) & (pleat == 0), 1.4, 0)) & (rr > half - 2.6)
            g.fill(m2, "cloth.light")
            g.paint(m2 & (pleat == 0), "accent2")
            if i in (0, 1):
                g.paint(m2, "accent2.shade")
