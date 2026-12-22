"""S_Meadow_*: the PUFFMEADOW sign over the hub portal: a garden sign on two timber arms. Cream letters with grass on
their shoulders, a green die-cut edge, and beside PUFF a big flower that a bee visits. Sign = everything still; the
flower's petals and heart, its two leaves, the bee, its wings and the two vines are the moving pieces."""
import numpy as np

from _sign import art, canvas, disc, finish, grow, lettering, mask, put, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["meadow_a"]}
META = {"name": "S_Meadow", "size": (56, 34, 12), "budget": 2200, **M, "variants": {
    "Sign": {},
    "Petal": {"meta": {"size": (8, 9, 4), "budget": 200}},
    "Heart": {"meta": {"size": (8, 8, 4), "budget": 200}},
    "Leaf": {"meta": {"size": (12, 8, 4), "budget": 200}},
    "Vine": {"meta": {"size": (6, 16, 4), "budget": 260}},
    "Bee": {"meta": {"size": (18, 12, 10), "voxel": 0.25, "budget": 400}},
    "Wing": {"meta": {"size": (6, 8, 2), "voxel": 0.25, "budget": 120}}}}


def sign(g):
    # arms back to the arch, a beam under the words
    for u in (12, 40):
        g.box(u, 6, 7, u + 4, 10, 12, "bark")
        g.box(u, 9, 7, u + 4, 10, 12, "bark.light")
    c, inkm, em = lettering(g, [("PUFF", 5, 17), ("MEADOW", 6, 5)], z=1, fill="trim", lit="trim", low="path.shade",
                            edge="leaf", edge_lit="leaf.light", rim=2, depth=(2, 2, 3))
    # turf laid ON the letters, over the ink: it never covers a stroke (it did once, and MEADOW read as MEAUUW)
    top = c & ~np.roll(c, -1, 1)
    for u, y in zip(*np.nonzero(top)):
        if y in (13, 25):
            g.box(u, y + 1, 0, u + 1, y + 2, 4, "jelly_lime")
            if (u * 7 + y) % 5 == 0:
                g.set(u, y + 2, 1, "jelly_lime")
            if (u * 5 + y) % 6 == 0:
                g.set(u, y, 0, "jelly_lime")
    # a tuft and small flowers along the green edge
    lip = em & ~np.roll(em, -1, 1)
    for u, y in zip(*np.nonzero(lip)):
        if y > 24 and u < 34 and (u % 6) in (1, 2, 3):
            g.box(u, y + 1, 5, u + 1, y + 2 + (u % 6 == 2), 7, "jelly_lime")
    for u, y, role in ((9, 28, "snow"), (22, 28, "jelly"), (53, 13, "snow"), (3, 3, "jelly")):
        g.box(u - 1, y, 4, u + 2, y + 1, 5, role); g.box(u, y - 1, 4, u + 1, y + 2, 5, role); g.set(u, y, 4, "gold")
    # the flower's stalk grows out of MEADOW behind the D and O
    g.box(43, 15, 5, 45, 24, 7, "leaf"); g.box(43, 15, 5, 44, 24, 6, "leaf.light")


def petal(g):
    rows = ["..PP..", ".PPPP.", "PPPPPP", "PPLLPP", "PPLLPP", ".PLLP.", ".PLLP.", "..LL..", "..LL.."]
    art(g, rows, 1, 0, 1, 3, {"P": "jelly", "L": "jelly.light"})
    m = canvas(g)
    for r, row in enumerate(rows):
        for i, ch in enumerate(row):
            m[1 + i, 8 - r] = ch != "."
    slab(g, grow(m, 1, round_=False), 2, 4, "jelly.shade")


def heart(g):
    disc(g, 4, 4, 4.1, 1, 4, "ink")
    disc(g, 4, 4, 3.2, 0, 3, "gold")
    for u, y in ((2, 5), (4, 3), (5, 5), (3, 2)):
        g.box(u, y, 0, u + 1, y + 1, 1, "orange")


def leaf(g):
    art(g, ["...LLLL...", ".LLLLLLLL.", "GGGGGGGGGG", ".GGGGGGGG.", "...GGGG..."], 1, 1, 1, 3, {"L": "jelly_lime", "G": "leaf.light"})
    g.box(0, 3, 0, 9, 4, 1, "leaf")


def vine(g):
    y = 15
    for k in range(5):
        u = 2 + (k % 2)
        g.box(u, y - 2, 1, u + 1, y + 1, 3, "leaf")
        g.box(u - 2 + (k % 2) * 3, y - 2, 0, u + 1 + (k % 2) * 2, y, 2, "leaf.light" if k % 2 else "jelly_lime")
        y -= 3
    g.box(2, 0, 0, 5, 2, 3, "jelly"); g.box(3, 0, 0, 4, 1, 1, "gold")


def bee(g):
    # looking to the reader's right; the face is on its +u end, and it lands facing you
    g.chamfer_box(2, 2, 1, 16, 11, 9, "gold", corner=2, top=1, bottom=1)
    g.paint((g.Y >= 9) & g.is_("gold"), "gold.light")
    for u in (3, 7):
        g.paint((g.X >= u) & (g.X < u + 2), "ink")
    g.box(0, 5, 4, 3, 7, 6, "ink")
    for z in (0, 9):  # eyes wrap round the corner of the head
        g.box(13, 5, min(z, 8), 16, 9, max(z, 1) + (1 if z else 1), "ink")
        g.box(14, 7, z, 15, 8, z + 1, "snow")
    for z in (1, 7):
        g.box(16, 5, z, 17, 9, z + 2, "ink"); g.box(16, 7, z + (1 if z == 1 else 0), 17, 9, z + (2 if z == 1 else 1), "snow")
    g.box(16, 3, 4, 17, 4, 6, "berry"); g.box(16, 4, 0, 17, 5, 1, "jelly"); g.box(16, 4, 9, 17, 5, 10, "jelly")
    for z in (2, 7):
        g.box(13, 10, z, 14, 12, z + 1, "ink")


def wing(g):
    art(g, [".SS...", "SSSS..", "SSSSS.", "SSSSSS", ".SSSSS", ".SSSSS", "..SSSS", "...SS."], 0, 0, 0, 2, {"S": "ice"})
    art(g, ["......", ".SS...", ".SSS..", ".SSSS.", "..SSS.", "..SSS.", "...S..", "......"], 0, 0, 0, 1, {"S": "snow"})


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
