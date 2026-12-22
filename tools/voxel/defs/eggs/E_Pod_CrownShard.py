"""Crown Shard Pod (Crystal 20): a sapphire egg whose crown is broken. Six shards wander round it, find their places,
lock into a crown and scatter again."""
from _eggkit import *

META = meta(["Low", "Up", "Shard", "Gem"], budget=2400)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=9.5, H=24, seam=13, bite=2, teeth=4, cut=0.85, course=2)
    m = E.cut(part)
    if m.any():
        s = E.sector(8, 0.0625)
        band = np.where(g.Y < 6, 0, np.where(g.Y < 12, 1, np.where(g.Y < 18, 2, 3)))
        k = (s * 2 + band) % 3
        for i, role in enumerate(("jelly_blue.dark", "sky.dark", "jelly_blue.shade")):
            g.paint(m & (k == i), role)
        f = (E.a / (2 * math.pi) * 8 + 0.5) % 1.0
        g.paint(m & E.surface & (np.abs(f - 0.5) < 0.06 * 9 / np.maximum(E.prof, 3)) & (g.Y > 6) & (g.Y < 18), "stone.light")  # silver edges
        for y in (5, 18):
            b = (E.rr <= E.prof + 0.9) & (E.rr > E.prof - 1.2) & (g.Y >= y) & (g.Y < y + 2) & (E.up if part == "Up" else ~E.up)
            g.fill(b, "snow.shade")
            g.paint(b & (g.Y == y), "stone")
        if part == "Low":
            for k in range(4):
                g.fill(E.spot(k * 90, 10, 2.6) & (E.rr > E.prof - 1.2), "snow.shade")
                t = math.radians(k * 90)
                pr = float(E.prof[0, 10, 0])
                ball(g, 20 + math.sin(t) * (pr + 0.4), 10.5, 20 - math.cos(t) * (pr + 0.4), 1.7, "accent", "accent.light")
        E.inside(part)
    if part == "Shard":
        # one shard in its place in the crown (front); the game puts six round the top
        crystal(g, 20, 21, 13, 14, 3.0, "flower_b.light", lean=(0, -0.16), light="snow.light", shade="flower_b")
        g.box(17, 21, 11, 23, 23, 15, "snow.shade")
        g.box(18, 21, 11, 22, 22, 15, "stone")
    if part == "Gem":
        for y in range(27, 37):
            h = (y - 26) if y < 30 else (37 - y) * 0.6
            h = max(0.5, round(h * 2) / 2)
            mm = (np.abs(g.X + .5 - 20) + np.abs(g.Z + .5 - 20) <= h + 0.6) & (g.Y == y)
            g.fill(mm, "accent.light")
            x, z = g.X + .5 - 20, g.Z + .5 - 20
            g.paint(mm & (x < 0) & (z < 0), "snow.light")
            g.paint(mm & (x > 0) & (z > 0), "accent")
