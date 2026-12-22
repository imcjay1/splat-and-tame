"""Anvil Pod (Storm 10): an iron egg being forged. The hammer lifts, waits, strikes the anvil on its head, and the whole
egg rings."""
from _eggkit import *

META = meta(["Low", "Up", "Hammer", "Heat"], budget=1700)


def build(g, ctx):
    part = ctx.params["part"]
    E = Egg(g, R=8.5, H=20, seam=9, bite=2, teeth=7)
    m = E.cut(part)
    if m.any():
        E.lit(m, "metal", "metal.light", "metal.shade", hi=0.7, lo=0.22)
        for k in range(6):  # straps with rivets
            f = np.abs(((E.a / (2 * math.pi) * 6) + 0.5) % 1.0 - 0.5)
            g.paint(m & (f < 0.09), "metal.dark")
        for y in (4, 14):
            for k in range(12):
                g.paint(m & E.spot(k * 30, y, 0.8), "gold.light")
        glowing = E.surface & (np.abs(g.Y - E.edge) < 1.1)
        g.paint(m & glowing, "roof")
        E.inside(part)
    if part == "Up":
        g.fill((g.Y >= 17), None)
        # the anvil: waist, table, horn (left) and heel (right)
        g.box(15, 16, 16, 25, 18, 24, "metal.shade")
        g.box(12, 18, 15, 27, 22, 25, "metal.light")
        g.box(12, 18, 15, 27, 19, 25, "metal")
        for i in range(7):
            h = max(1, 3 - i // 2)
            w = max(1, 4 - (i + 1) // 2)
            g.box(27 + i, 22 - h, 20 - w, 28 + i, 22, 20 + w, "metal.light")
        g.box(9, 20, 17, 12, 22, 23, "metal.light")
        g.box(17, 21, 17, 23, 22, 23, "metal.dark")
    if part == "Hammer":
        # at rest with its head on the table and its handle out to the right and up
        g.box(17, 22, 16, 23, 27, 24, "scorch")
        g.box(17, 22, 16, 23, 23, 24, "scorch.dark")
        g.box(16, 23, 15, 24, 26, 17, "scorch.light")
        g.box(16, 23, 23, 24, 26, 25, "scorch.light")
        g.box(6, 24, 19, 17, 26, 21, "wood")
        g.box(5, 24, 19, 9, 26, 21, "wood.dark")
        g.box(18, 27, 18, 22, 28, 22, "gold")
        g.box(23, 24, 19, 25, 26, 21, "wood.light")
    if part == "Heat":
        # the hot seam: a hair proud of the shell, so it can brighten and fade by itself
        g.fill((E.r <= E.prof + 0.45) & (E.r > E.prof - 1.3) & (np.abs(g.Y - E.edge) < 0.6), "glow")
