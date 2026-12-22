"""Squall Pod (Storm 5): an egg in a yellow sou'wester, followed everywhere by one small angry rain cloud."""
from _eggkit import *

META = meta(["Low", "Up", "Hat", "Cloud", "Rain"], budget=1600)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20)
    m = E.cut(part)
    if m.any():
        g.paint(m, "leaf_alt.shade")
        w = np.round(1.6 * np.sin(E.a * 5))
        for y, role in ((3, "leaf_alt.dark"), (8, "leaf_alt"), (12, "leaf_alt.light")):
            g.paint(m & (g.Y >= y + w) & (g.Y < y + 2 + w), role)
        g.paint(m & (g.Y < 2), "leaf_alt.dark")
        E.inside(part)
    if part == "Hat":
        # brim: short at the front, long at the back, then the crown
        X, Z = g.X + .5 - 20, g.Z + .5 - 20
        br = (np.sqrt(X * X + (Z - 1.5) ** 2) <= 10.2) & (g.Y >= 14) & (g.Y < 16) & (E.r > E.prof - 0.5)
        g.fill(br, "gold")
        g.paint(br & (g.Y == 14), "gold.shade")
        g.fill((np.sqrt(X * X + (Z - 1.5) ** 2) <= 10.6) & (Z > 6) & (g.Y >= 12) & (g.Y < 14) & (E.r > 8.6), "gold.shade")
        cr = (E.r <= E.prof + 1.2) & (E.r > E.prof - 0.4) & (g.Y >= 16) & (g.Y < 21)
        g.fill(cr, "cloth2")
        g.paint(cr & (g.Y == 16), "sky.shade")
        disc(g, 20, 20, 4.4, 20, 22, "cloth2")
        disc(g, 20, 20, 2.4, 22, 23, "cloth2.light")
    if part == "Cloud":
        for x, y, z, r, role in ((20, 25, 7, 3.8, "cloud_dark"), (15.5, 24, 7, 3.0, "cloud_dark"), (24.5, 24, 7, 3.1, "cloud_dark"), (22, 27, 8, 2.6, "cloud_grey"), (17, 26.5, 8, 2.4, "cloud_grey")):
            ball(g, x, y, z, r, role)
        g.fill((g.Y < 23) & g.solid, None)
        g.paint(g.solid & (g.Y == 23), "cloud_dark.shade")
        # a scowl
        g.box(17, 25, 3, 19, 26, 5, "ink"); g.box(18, 24, 3, 19, 25, 5, "ink")
        g.box(21, 25, 3, 23, 26, 5, "ink"); g.box(21, 24, 3, 22, 25, 5, "ink")
    if part == "Rain":
        # repeating drops: slides down 4 voxels and starts again; the top hides in the cloud, the bottom in the podium
        for i, (x, z) in enumerate(((15, 6), (18, 8), (20, 5), (23, 7), (25, 6), (17, 5), (22, 9))):
            for y in range(1 + (i * 3) % 4, 24, 4):
                g.box(x, y, z, x + 1, y + 2, z + 1, "water.light" if i % 2 else "water")
