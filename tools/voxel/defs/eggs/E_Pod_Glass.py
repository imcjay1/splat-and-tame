"""Glass Pod (Crystal 10): a gold lantern of thin glass. A prism floats inside and two hoops swing round it until all
three line up and it flares."""
from _eggkit import *

META = meta(["Low", "Up", "Prism", "HoopA", "HoopB"], budget=2200)


def hoop(g, r, role, light):
    """A thin hoop in the X-Y plane, centred on the egg's middle (20, 11)."""
    d = np.sqrt((g.X + .5 - 20) ** 2 + (g.Y + .5 - 14) ** 2)
    m = (d <= r + 0.15) & (d > r - 1.35) & (g.Z >= 19) & (g.Z < 21)
    g.fill(m, role)
    for a in (45, 135, 225, 315):
        t = math.radians(a)
        x, y = 20 + math.sin(t) * (r - 0.6), 14 + math.cos(t) * (r - 0.6)
        g.box(round(x) - 1, round(y) - 1, 18, round(x) + 1, round(y) + 1, 22, light)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9, H=22, seam=12, bite=0, cut=0.7, wall=1.0)
    if part in ("Low", "Up"):
        m = E.cut(part)
        g.paint(m, "glass")
        g.paint(m & (g.Y > 15), "glass.light")
        thick = (E.rr <= E.prof + 0.6) & (E.rr > E.prof - 1.4) & (g.Y < 22)
        half = E.up if part == "Up" else ~E.up
        f = (E.a / (2 * math.pi) * 8) % 1.0
        # gold leading: eight ribs, a belt, a foot
        rib = thick & half & (np.abs(f - 0.5) < 0.045 * 9 / np.maximum(E.prof, 3)) & (g.Y >= 2) & (g.Y < 20)
        g.fill(rib, "gold")
        belt = (E.rr <= E.prof + 0.8) & (E.rr > E.prof - 1.4) & ((g.Y == 11) | (g.Y == 12)) & half
        g.fill(belt, "gold")
        g.paint(belt & (g.Y == 11), "gold.shade")
        if part == "Low":
            disc(g, 20, 20, 6.4, 0, 2, "gold.shade")
            disc(g, 20, 20, 5.4, 2, 3, "gold")
        else:
            disc(g, 20, 20, 4.4, 20, 22, "gold")
            disc(g, 20, 20, 2.6, 22, 24, "gold.light")
            g.box(18, 24, 19, 19, 28, 21, "gold")
            g.box(21, 24, 19, 22, 28, 21, "gold")
            g.box(18, 27, 19, 22, 28, 21, "gold.light")
    if part == "Prism":
        for y in range(5, 18):
            h = (y - 4) * 0.8 if y < 10 else (18 - y) * 0.55
            h = max(0.5, round(h * 2) / 2)
            m = (np.abs(g.X + .5 - 20) + np.abs(g.Z + .5 - 20) <= h + 0.6) & (g.Y == y)
            g.fill(m, "flower_b.light")
            x, z = g.X + .5 - 20, g.Z + .5 - 20
            g.paint(m & (x > 0) & (z < 0), "accent.light")
            g.paint(m & (x < 0) & (z > 0), "ice.light")
            g.paint(m & (x > 0) & (z > 0), "cloth2.light")
        g.box(19, 9, 19, 21, 12, 21, "glow")
    if part == "HoopA":
        hoop(g, 13, "gold", "gold.light")
    if part == "HoopB":
        hoop(g, 15, "stone.light", "flower_b.light")
