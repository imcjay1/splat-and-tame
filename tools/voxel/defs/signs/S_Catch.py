"""S_Catch_*: the CATCH PETS gantry over the mouth of the Puff Bridge: the words, and under them a board with an arrow
that a roller paints again and again. Moving: Dab1 to Dab4 (the paint), Roller, Bucket."""
from _sign import art, canvas, finish, grow, lettering, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["hub"]}
META = {"name": "S_Catch", "size": (56, 50, 12), "budget": 2600, **M, "variants": {
    "Sign": {},
    "Post": {"meta": {"size": (6, 62, 6), "budget": 400}},
    "Dab1": {"rows": (0, 5), "meta": {"size": (24, 5, 2), "budget": 120}},
    "Dab2": {"rows": (5, 9), "meta": {"size": (24, 5, 2), "budget": 120}},
    "Dab3": {"rows": (9, 13), "meta": {"size": (24, 5, 2), "budget": 180}},
    "Dab4": {"rows": (13, 18), "meta": {"size": (24, 5, 2), "budget": 140}},
    "Roller": {"meta": {"size": (16, 14, 6), "budget": 300}},
    "Bucket": {"meta": {"size": (8, 12, 8), "budget": 300}}}}
ARROW = [".......PPPPPPPPPP......."] * 9 + ["..PPPPPPPPPPPPPPPPPPPP..", ".PPPPPPPPPPPPPPPPPPPPPP.", "..PPPPPPPPPPPPPPPPPPPP..", "...PPPPPPPPPPPPPPPPPP...",
         ".....PPPPPPPPPPPPPP.....", ".......PPPPPPPPPP.......", ".........PPPPPP.........", "..........PPPP..........", "...........PP..........."]
AU, AY = 16, 3  # the arrow's corner on the sign


def _arrow(g, u, y, rows, top):
    m = canvas(g)
    for r in range(*rows):
        for i, ch in enumerate(ARROW[r]):
            if ch == "P":
                m[u + i, y + top - r] = True
    return m


def sign(g):
    # beam and hangers
    g.box(2, 45, 5, 54, 48, 10, "bark"); g.box(2, 47, 5, 54, 48, 10, "wood.light")
    # a second beam between the words and the arrow
    lettering(g, [("CATCH", 11, 36), ("PETS", 14, 25)], z=1, fill="trim", lit="snow", low="cloth2.light", edge="orange", edge_lit="orange.light", depth=(2, 2, 3))
    for u in (14, 40):
        g.box(u, 21, 6, u + 2, 24, 8, "metal")
    # the board: planks with the arrow's stencil, so it points even before the paint is on
    g.box(12, 0, 6, 44, 23, 9, "bark"); g.box(13, 1, 5, 43, 22, 7, "trim")
    for y in range(6, 22, 5):
        g.box(13, y, 5, 43, y + 1, 6, "cloth2.light")
    m = _arrow(g, AU, AY, (0, 18), 17)
    slab(g, grow(m, 1, round_=False), 4, 6, "ink", only_empty=False)
    slab(g, m, 4, 5, "stone.shade", only_empty=False)


def post(g):
    g.chamfer_box(0, 0, 0, 6, 5, 6, "stone", corner=1); g.box(0, 4, 0, 6, 5, 6, "stone.light")
    g.box(1, 5, 1, 5, 60, 5, "bark"); g.box(1, 5, 1, 2, 60, 2, "bark.light")
    for y in (12, 30, 48):
        g.box(0, y, 0, 6, y + 2, 6, "orange")
    g.box(0, 60, 0, 6, 62, 6, "orange"); g.box(0, 61, 0, 6, 62, 6, "orange.light")


def dab(g, rows):
    m = _arrow(g, 0, 0, rows, rows[1] - 1)
    slab(g, m, 0, 2, "jelly_lime")
    # wet streaks
    for i in range(24):
        if (i * 5) % 7 < 2:
            col = m[i]
            for y in range(g.H):
                if col[y]:
                    g.set(i, y, 0, "jelly_lime.light")


def roller(g):
    g.box(1, 8, 0, 15, 13, 5, "jelly_lime"); g.box(1, 12, 0, 15, 13, 5, "jelly_lime.light"); g.box(1, 8, 0, 15, 9, 5, "jelly_lime.shade")
    g.box(0, 9, 1, 1, 12, 4, "metal"); g.box(15, 9, 1, 16, 12, 4, "metal")
    g.box(15, 5, 2, 16, 10, 4, "metal"); g.box(7, 5, 2, 16, 6, 4, "metal"); g.box(7, 0, 1, 10, 6, 5, "jelly_blue")


def bucket(g):
    g.box(0, 5, 3, 1, 11, 5, "metal"); g.box(7, 5, 3, 8, 11, 5, "metal"); g.box(0, 11, 3, 8, 12, 5, "metal")
    g.chamfer_box(1, 0, 1, 7, 7, 7, "metal.light", corner=1); g.box(1, 6, 1, 7, 7, 7, "jelly_lime"); g.box(2, 4, 0, 4, 7, 1, "jelly_lime"); g.box(5, 5, 0, 6, 7, 1, "jelly_lime")


def build(g, ctx):
    p = ctx.params
    if "rows" in p:
        dab(g, p["rows"])
    else:
        globals()[p["variant"].lower()](g)
    finish(g)
