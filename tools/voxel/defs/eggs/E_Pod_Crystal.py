"""Crystal Pod (hub, Crystal 1): a cut-ice egg that grows. Three clusters push out of it one after another, chime, and
slip back in."""
from _eggkit import *

META = meta(["Low", "Up", "ShardA", "ShardB", "ShardC"], budget=1700)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20, cut=0.85, bite=3, teeth=4)
    m = E.cut(part)
    if m.any():
        s = E.sector(8, 0.0625)
        band = np.where(g.Y < 5, 0, np.where(g.Y < 11, 1, np.where(g.Y < 16, 2, 3)))
        k = (s + band) % 3
        for i, role in enumerate(("ice", "ice.light", "ice.shade")):
            g.paint(m & (k == i), role)
        g.paint(m & (g.Y < 2), "ice.dark")
        for a, y in ((22, 8), (-60, 14), (140, 9)):
            g.paint(m & E.spot(a, y, 1.2), "flower_b.light")
        E.inside(part)
    big = dict(role="flower_b", light="flower_b.light", shade="flower_b.shade")
    ic = dict(role="sky.light", light="ice.light", shade="sky")
    if part == "ShardA":
        crystal(g, 17, 15, 20, 15, 2.5, lean=(-0.22, 0.0), **big)
        crystal(g, 20, 16, 23, 10, 2.0, lean=(0.05, 0.25), **ic)
        crystal(g, 14, 12, 20, 9, 1.5, lean=(-0.5, -0.05), **ic)
    if part == "ShardB":
        crystal(g, 25, 11, 18, 12, 2.0, lean=(0.42, -0.1), **ic)
        crystal(g, 25, 12, 22, 9, 1.5, lean=(0.45, 0.2), **big)
    if part == "ShardC":
        crystal(g, 17, 3, 14, 9, 1.5, lean=(-0.25, -0.5), **big)
        crystal(g, 21, 2, 14, 7, 1.5, lean=(0.15, -0.55), **ic)
