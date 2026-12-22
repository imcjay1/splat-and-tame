"""Puffmeadow podiums: a turf-topped stone; a sawn tree stump with toadstools; the root throne of the Great Puff Tree."""
from _podkit import *

META = pmeta({"A": {"w": 24, "top": 14}, "B": {"w": 26, "top": 18}, "C": {"w": 38, "top": 24}}, budget=2600)


def toadstool(g, x, y, z, s=1, cap="berry"):
    g.box(x, y, z, x + 2, y + 2 + s, z + 2, "trim.light")
    g.box(x - 1, y + 2 + s, z - 1, x + 3, y + 4 + s, z + 3, cap)
    g.box(x, y + 4 + s, z, x + 2, y + 5 + s, z + 2, cap + ".light")
    g.set(x - 1, y + 3 + s, z, "trim.light"); g.set(x + 1, y + 3 + s, z - 1, "trim.light"); g.set(x + 2, y + 3 + s, z + 2, "trim.light")


def bloom(g, x, y, z, role):
    g.box(x, y, z, x + 1, y + 2, z + 1, "leaf")
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        g.set(x + dx, y + 2, z + dz, role)
    g.set(x, y + 2, z, "gold.light")


def build(g, ctx):
    v = ctx.params["variant"]
    P = Pod(g, g.W)
    if v == "A":
        m = P.disc(11.4, 0, 3, "rock")
        g.paint(m & (P.sector(11) % 2 == 0), "rock.light")
        g.paint(m & (g.Y == 0), "rock.shade")
        P.disc(9.8, 3, 6, "soil")
        P.disc(10.6, 5, 8, "grass")
        P.drip(10.6, 8, 15, 3, "grass", 1, 3, light="grass.light")
        g.paint(g.is_("grass") & (g.Y == 7), "grass.light")
        P.paint(7, 8)
        for a, role in ((52, "flower_a"), (70, "trim.light"), (128, "flower_a"), (205, "trim.light"), (292, "flower_a"), (310, "flower_a")):
            x, z = P.at(a, 9.2)
            bloom(g, int(x), 8, int(z), role)
        for a in (100, 230):
            x, z = P.at(a, 10.8)
            bloom(g, int(x), 3, int(z), "gold.light")
    if v == "B":
        m = P.disc(12.4, 0, 2, "rock")
        g.paint(m & (P.sector(13) % 2 == 0), "rock.light")
        m = P.disc(11.2, 2, 9, "bark.light")
        g.paint(m & (P.sector(26) % 3 == 0), "bark")
        m = P.disc(11.8, 8, 10, "bark")
        g.paint(m & (P.r < 10.6), "wood.light")
        for r in (9, 6.4, 4):  # growth rings
            g.paint(m & (np.abs(P.r - r) < 0.55) & (g.Y == 9), "wood")
        P.drip(11.6, 10, 17, 5, "leaf.light", 0, 3)
        P.paint(8.2, 10, seed=5)
        for a, s, c in ((62, 1, "berry"), (298, 2, "orange"), (180, 1, "berry")):
            x, z = P.at(a, 11.4)
            toadstool(g, int(x) - 1, 2, int(z) - 1, s, c)
        for a in (30, 150, 215, 330):
            P.post(a, 11.2, 4, 6, "glow")
    if v == "C":
        for r, y0, y1, role in ((18.6, 0, 2, "rock"), (16.8, 2, 4, "rock.light")):
            m = P.disc(r, y0, y1, role)
            g.paint(m & (P.sector(20) % 2 == 0), "rock.light" if role == "rock" else "rock")
        m = P.disc(12.6, 4, 10, "bark.light")
        g.paint(m & (P.sector(24) % 3 == 0), "bark")
        for k in range(6):  # roots: out over the steps and down
            a = k * 60 + 30
            for i, (r, y0, y1) in enumerate(((13, 5, 10), (14.5, 4, 9), (16, 4, 7), (17.4, 2, 5), (18, 0, 4))):
                P.post(a + i * 3, r, y0, y1, "bark" if k % 2 else "bark.light", 1.5 if False else 1)
        P.disc(15.4, 9, 12, "grass")
        P.drip(15.4, 12, 22, 7, "grass", 1, 4)
        g.paint(g.is_("grass") & (g.Y == 11), "grass.light")
        P.chunk()
        m = (P.r <= 13.6) & (P.r > 12.2) & (g.Y == 11)
        g.paint(m & g.is_any("grass", "grass.light"), "gold")
        P.paint(9.5, 12, seed=8, runs=())
        for k in range(6):
            a = k * 60
            P.post(a, 17, 2, 7, "rock.light")
            P.post(a, 17, 7, 9, "glow")
            P.post(a, 17, 9, 10, "gold")
        for k in range(8):
            x, z = P.at(k * 45 + 22, 14.6)
            bloom(g, int(x), 12, int(z), ("flower_a", "trim.light", "flower_a.light")[k % 3])
