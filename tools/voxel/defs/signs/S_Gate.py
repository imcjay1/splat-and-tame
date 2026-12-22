"""S_Gate_*: the board of a stage gate, one look an island. It hangs on an axle in front of the arch's crown: the front
has a pale panel for the price, the back is the island's colour with a big tick, and turning it over says "open". A real
padlock hangs under it. Pieces an island: Bracket (still: two arms and the axle), Board, Lock (body), Shackle."""
import numpy as np

from _sign import art, canvas, finish, grow, slab

ISL = {"Meadow": "meadow_a", "Candy": "candy_a", "Crystal": "crystal_a", "Storm": "storm_a"}
M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none"}
SIZE = {"Bracket": ((34, 8, 8), 220), "Board": ((32, 18, 6), 900), "Lock": ((14, 14, 6), 420), "Shackle": ((12, 12, 4), 160)}
META = {"name": "S_Gate", "size": (32, 18, 6), "budget": 900, **M, "variants": {
    f"{p}{i}": {"p": p, "isl": i, "meta": {"size": SIZE[p][0], "budget": SIZE[p][1], "texture": "unique" if p in ("Board", "Lock") else "shared", "palettes": [ISL[i]]}} for i in ISL for p in SIZE}}

TICK = ["..........##", ".........###", "........###.", "##.....###..", "###...###...", ".###.###....", "..#####.....", "...###......", "....#......."]
FRAME = {"Meadow": ("bark", "wood"), "Candy": ("wood", "jelly.light"), "Crystal": ("roof", "ice.light"), "Storm": ("roof", "metal")}


def bracket(g, isl):
    a = {"Meadow": "bark", "Candy": "jelly", "Crystal": "roof", "Storm": "metal"}[isl]
    for u in (0, 32):
        g.box(u, 2, 0, u + 2, 6, 8, a); g.box(u, 5, 0, u + 2, 6, 8, a + ".light")
    g.box(0, 3, 1, 34, 5, 3, "metal.shade" if isl != "Candy" else "snow")


def board(g, isl):
    dark, rim = FRAME[isl]
    W, H = g.W, g.H
    m = np.zeros((W, H), bool)
    m[2:30, 2:16] = True
    if isl == "Meadow":  # a slab of timber, corners knocked off
        m[2, 2] = m[29, 2] = m[2, 15] = m[29, 15] = False
    elif isl == "Candy":  # a biscuit: scalloped edge
        for u in range(3, 30, 6):
            m[u:u + 3, 1] = True; m[u:u + 3, 16] = True
        m[1, 6:12] = True; m[30, 6:12] = True
    elif isl == "Crystal":  # a cut plate: steps off each corner
        for k in range(4):
            for u, y in ((2 + k, 2), (29 - k, 2), (2 + k, 15), (29 - k, 15)):
                for j in range(4 - k):
                    m[u, y + (j if y == 2 else -j)] = False
    else:  # riveted steel with lugs
        m[1, 5:13] = True; m[30, 5:13] = True
    slab(g, grow(m, 1, round_=False), 1, 5, "ink")
    slab(g, m, 0, 6, rim, only_empty=False)
    inner = np.zeros_like(m); inner[4:28, 4:14] = True
    if isl == "Crystal":
        for u, y in ((4, 4), (27, 4), (4, 13), (27, 13), (5, 4), (26, 4), (5, 13), (26, 13), (4, 5), (27, 5), (4, 12), (27, 12)):
            inner[u, y] = False
    slab(g, grow(inner, 1, round_=False) & m, 0, 1, dark, only_empty=False)
    slab(g, inner, 0, 1, "trim" if isl != "Storm" else "snow", only_empty=False)
    # the other side
    slab(g, grow(inner, 1, round_=False) & m, 5, 6, "leaf.shade" if isl == "Meadow" else dark, only_empty=False)
    slab(g, inner, 5, 6, "jelly_lime", only_empty=False)
    t = np.zeros_like(m)
    for r, row in enumerate(TICK):
        for i, ch in enumerate(row):
            if ch == "#":
                t[10 + i, 5 + r] = True  # upside down: the board turns over top to bottom, which puts it right
    slab(g, grow(t, 1, round_=False) & inner, 5, 6, "ink", only_empty=False)
    slab(g, t, 5, 6, "snow", only_empty=False)
    # what makes it this island's
    if isl == "Meadow":
        for u, y in ((1, 14), (3, 16), (5, 15), (26, 16), (28, 15), (30, 13)):
            g.box(u - 1, y - 1, 0, u + 2, y + 1, 6, "leaf.light" if u % 2 else "jelly_lime")
        for u, y in ((2, 16), (29, 16)):
            g.box(u - 1, y, 0, u + 1, y + 1, 1, "jelly"); g.set(u, y - 1, 0, "gold")
    elif isl == "Candy":
        for u in range(2, 30):
            n = (2, 3, 2, 4)[(u // 5) % 4]
            g.box(u, 17 - n, 0, u + 1, 17, 1, "jelly")
        for i, u in enumerate((3, 9, 15, 22, 27)):
            g.box(u, 2 + i % 2, 0, u + 2, 3 + i % 2, 1, ("accent", "cloth", "jelly_blue")[i % 3])
    elif isl == "Crystal":
        for u, h, r in ((8, 2, "cloth"), (12, 2, "glass"), (15, 2, "cloth"), (19, 2, "glass"), (22, 2, "cloth")):
            g.box(u, 16, 1, u + 2, 16 + h, 5, r)
        g.box(15, 0, 1, 17, 2, 5, "glass")
    else:
        for u in (3, 28):
            for y in (3, 14):
                for z in (0, 5):
                    g.set(u, y, z, "accent")
        for u in range(5, 27):
            if (u // 2) % 2:
                g.box(u, 15, 0, u + 1, 16, 1, "accent"); g.box(u, 2, 0, u + 1, 3, 1, "accent")


def lock(g, isl):
    c = canvas(g)
    role = {"Meadow": "gold", "Candy": "jelly", "Crystal": "jelly_blue", "Storm": "accent"}[isl]
    if isl == "Candy":  # a heart
        for y, a, b in ((1, 6, 8), (2, 5, 9), (3, 4, 10), (4, 3, 11), (5, 2, 12), (6, 1, 13), (7, 1, 13), (8, 1, 13), (9, 1, 13), (10, 2, 12)):
            c[a:b, y] = True
    elif isl == "Crystal":  # a gem
        for y, a, b in ((1, 5, 9), (2, 4, 10), (3, 3, 11), (4, 2, 12), (5, 1, 13), (6, 1, 13), (7, 1, 13), (8, 2, 12), (9, 3, 11), (10, 4, 10)):
            c[a:b, y] = True
    else:
        c[1:13, 1:11] = True
        if isl == "Meadow":
            c[1, 1] = c[12, 1] = c[1, 10] = c[12, 10] = False
    slab(g, grow(c, 1, round_=False), 1, 5, "ink")
    slab(g, c, 0, 6, role, only_empty=False)
    top = c.copy(); top[:, :9] = False
    slab(g, top, 0, 6, role + ".light", only_empty=False)
    low = c.copy(); low[:, 3:] = False
    slab(g, low, 0, 6, role + ".shade", only_empty=False)
    if isl == "Storm":
        art(g, ["..KK", ".KK.", "KKKK", ".KK.", "KK.."], 5, 4, 0, 1, {"K": "ink"})
    else:  # a fat keyhole (a paw was tried: at this size it reads as a shouting face)
        art(g, [".KK.", "KKKK", "KKKK", ".KK.", ".KK."], 5, 4, 0, 1, {"K": "ink"})


def shackle(g, isl):
    r = "metal.light" if isl != "Candy" else "snow"
    g.box(1, 0, 0, 4, 9, 4, r); g.box(8, 0, 0, 11, 9, 4, r); g.box(1, 8, 0, 11, 11, 4, r)
    g.box(1, 10, 0, 2, 11, 4, None); g.box(10, 10, 0, 11, 11, 4, None)
    g.box(1, 0, 0, 2, 9, 1, "metal"); g.box(8, 0, 0, 9, 8, 1, "metal")


def build(g, ctx):
    globals()[ctx.params["p"].lower()](g, ctx.params["isl"])
    finish(g)
