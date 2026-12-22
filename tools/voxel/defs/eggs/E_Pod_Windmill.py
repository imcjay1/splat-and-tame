"""Windmill Pod (Meadow 5): the egg is a little plaster mill, with a tiled cap and four sails that catch gusts."""
from _eggkit import *

META = meta(["Low", "Up", "Sails"])


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8, H=20, seam=12, bite=0)
    m = E.cut(part)
    if part == "Low":
        E.lit(m, "trim", None, None)
        g.paint(m & (g.Y < 4), "rock")
        g.paint(m & (g.Y < 4) & ((E.sector(12) + g.Y // 2) % 2 == 0), "rock.light")
        door = (abs(E.x) < 2.1) & (g.Y < 7) & (g.Z < 16)
        g.paint(m & door, "choc.light")
        g.paint(m & door & (g.Y >= 6), "wood.light")
        g.paint(m & (abs(abs(E.a) - 1.55) < 0.22) & (g.Y >= 7) & (g.Y < 10), "sky")
        for s in range(4):  # timber posts
            g.paint(m & (E.sector(8, 0.0625) == s * 2 + 1) & (abs(E.x) + abs(E.z) > 9.6) & (g.Y >= 4), "wood")
        E.inside(part)
    if part == "Up":
        # the cap overhangs the wall by a voxel and is tiled in two reds
        eave = (E.r <= 9.2) & (E.r > 6) & (g.Y >= 12) & (g.Y < 14)
        g.fill(eave, "roof")
        rows = (g.Y - 12) // 2
        tiles = (E.sector(16, 0.0) + rows) % 2 == 0
        top = g.solid
        g.paint(top, "roof")
        g.paint(top & tiles, "roof.light")
        g.paint(top & (g.Y == 12), "roof.shade")
        g.box(19, 20, 19, 21, 22, 21, "gold")
        g.box(18, 19, 18, 22, 20, 22, "gold.shade")
        E.inside(part)
    if part == "Sails":
        cy = 13
        g.box(18, cy - 2, 7, 22, cy + 2, 11, "wood.shade")
        g.box(19, cy - 1, 6, 21, cy + 1, 7, "gold")
        for k in range(4):
            for i in range(2, 11):
                for j in range(-1, 3):
                    spar = j == 0
                    role = "wood" if spar or i == 10 else ("berry" if i >= 8 else "trim.light")
                    if not spar and i < 3:
                        continue
                    u, v = i, j
                    for _ in range(k):
                        u, v = -v, u
                    x, y = 20 + (u if u >= 0 else u), cy + (v if v >= 0 else v)
                    g.set(x if x < 20 or k % 2 == 0 else x, y, 8, role)
        # the lattice above is on integer cells: mirror-true by drawing each blade from the hub's own edge
        g.data[:, :, 8] = 0
        def blade(px, py, sx, sy):
            for i in range(2, 11):
                for j in range(-2, 2):
                    if j in (-2,) and i < 4:
                        continue
                    role = "wood" if j == 1 else ("berry" if i in (8, 9) else ("wood.light" if i % 3 == 1 else "trim.light"))
                    a, b = i, j
                    if px:
                        x = 20 + a if px > 0 else 19 - a
                        y = cy + (b if px > 0 else -1 - b)
                    else:
                        y = cy + a if py > 0 else cy - 1 - a
                        x = 20 + ((-1 - b) if py > 0 else b)
                    g.set(x, y, 8, role)
        blade(1, 0, 0, 0); blade(-1, 0, 0, 0); blade(0, 1, 0, 0); blade(0, -1, 0, 0)
