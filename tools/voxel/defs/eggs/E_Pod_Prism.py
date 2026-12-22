"""Prism Pod (hub rare slot): a puzzle egg. Its three rings twist the rainbow out of line, solve it again, and the star
on top flares when every stripe meets."""
from _eggkit import *

META = meta(["Low", "Mid", "Up", "Star", "Mote"], budget=1900)
RAINBOW = ("berry", "orange", "cloth2", "grass", "leaf_alt", "sky", "flower_b", "accent")


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=23, belly=0.42, seam=15, bite=0)
    if part in ("Low", "Mid", "Up"):
        lo, hi = {"Low": (0, 7), "Mid": (7, 15), "Up": (15, 23)}[part]
        m = E.shell & (g.Y >= lo) & (g.Y < hi)
        s = E.sector(8, 0.0625)
        for i, role in enumerate(RAINBOW):
            g.fill(m & (s == i), role)
            g.paint(m & (s == i) & (g.Y > 17), role + ".light")
        # a pearl bead between the stripes, and a gold rim where the rings meet
        rim = (E.r <= E.prof + 0.7) & (E.r > E.prof - 1.3) & (((g.Y == lo) & (part != "Low")) | ((g.Y == hi - 1) & (part != "Up")))
        g.fill(rim, "gold")
        g.paint(rim & (g.Y == lo) & (part != "Low"), "gold.light")
        if part == "Low":
            disc(g, 20, 20, 5.6, 0, 1, "gold.shade")
        if part == "Up":
            disc(g, 20, 20, 3, 21, 24, "gold")
        g.paint(E.shell & (E.r <= np.where(E.prof > 1.2, E.prof - 1.2, 0)) & (g.Y > 1) & (g.Y < 21), "ink.light")
    if part == "Star":
        pts = [(20 + math.sin(math.radians(k * 36)) * (6.4 if k % 2 == 0 else 3.0), 30.5 + math.cos(math.radians(k * 36)) * (6.4 if k % 2 == 0 else 3.0)) for k in range(10)]
        px, py = g.X + .5, g.Y + .5
        inside = np.zeros(g.shape, bool)
        j = 9
        for i in range(10):
            (xi, yi), (xj, yj) = pts[i], pts[j]
            c = ((yi > py) != (yj > py)) & (px < (xj - xi) * (py - yi) / (yj - yi + 1e-9) + xi)
            inside ^= c
            j = i
        g.fill(inside & (g.Z >= 19) & (g.Z < 21), "glow")
        d = (np.abs(px - 20) + np.abs(py - 30.5) <= 2.6)
        g.fill(inside & d & (g.Z >= 18) & (g.Z < 22), "glow.light")
    if part == "Mote":
        for y, h in ((13, 1), (14, 2), (15, 2), (16, 1)):
            mm = (np.abs(g.X + .5 - 20) + np.abs(g.Z + .5 - 6) <= h + 0.1) & (g.Y == y)
            g.fill(mm, "snow.light")
            g.paint(mm & (g.X >= 20), "accent.light")
            g.paint(mm & (g.X < 20) & (g.Z >= 6), "ice")
