"""S_Storm_*: the THUNDERHEAD sign: a riveted slate name plate on springs under a thundercloud, a lightning rod with
three charge rings, wind cups. Moving: Word (the plate, with Lit in front of it), CloudL, CloudR, Charge (a lit ring), Bolt, Cups."""
from _sign import canvas, finish, lettering, mask, put, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["storm_a"]}
META = {"name": "S_Storm", "size": (64, 40, 12), "budget": 1500, **M, "variants": {
    "Mast": {},
    "Word": {"meta": {"size": (58, 30, 8), "budget": 1900}},
    "CloudL": {"meta": {"size": (20, 9, 8), "voxel": 1.0, "budget": 700}},
    "CloudR": {"meta": {"size": (16, 8, 8), "voxel": 1.0, "budget": 600}},
    "Lit": {"meta": {"size": (58, 30, 2), "budget": 700, "palettes": ["hub"]}},
    "Charge": {"meta": {"size": (10, 4, 10), "budget": 80}},
    "Bolt": {"meta": {"size": (12, 24, 2), "budget": 160, "palettes": ["hub"]}},
    "Cups": {"meta": {"size": (14, 5, 14), "budget": 260}}}}


def mast(g):
    # the beam the legs carry
    g.box(1, 0, 8, 63, 3, 12, "metal"); g.box(1, 2, 8, 63, 3, 12, "metal.light")
    for u in range(4, 62, 8):
        g.box(u, 1, 7, u + 1, 2, 8, "accent")
    for u in (10, 42):
        g.box(u, 3, 9, u + 4, 27, 12, "roof")
    # two steel arms with hooks for the springs, and the rod on the right
    for u in (10, 42):
        g.box(u, 27, 5, u + 4, 31, 12, "metal"); g.box(u, 30, 5, u + 4, 31, 12, "metal.light")
        g.box(u + 1, 24, 6, u + 3, 27, 8, "metal.shade")
        g.box(u, 25, 5, u + 4, 26, 9, "accent.shade")
    g.box(56, 4, 6, 63, 8, 12, "metal"); g.box(56, 7, 6, 63, 8, 12, "metal.light")
    g.box(58, 0, 4, 62, 14, 8, "roof"); g.box(57, 0, 3, 63, 2, 9, "metal.shade"); g.box(57, 12, 3, 63, 14, 9, "metal")
    g.box(59, 14, 5, 61, 34, 7, "metal.light")
    for y in (16, 21, 26):  # unlit rings
        g.box(57, y, 3, 63, y + 2, 9, "roof.light"); g.box(58, y, 2, 62, y + 2, 10, "roof.light")
    g.box(58, 32, 4, 62, 36, 8, "accent"); g.box(59, 36, 5, 61, 38, 7, "accent.light")
    # the wind cups' post on the left
    g.box(1, 4, 6, 4, 8, 12, "metal"); g.box(1, 0, 5, 4, 30, 8, "metal.shade"); g.box(1, 0, 5, 2, 30, 6, "metal.light")


def word(g):
    lettering(g, [("THUNDER", 5, 17), ("HEAD", 15, 5)], z=0, fill="accent", lit="accent.light", low="accent.shade", edge="roof",
              edge_lit="metal.light", depth=(2, 2, 3))
    for u, y in ((3, 28), (54, 28), (3, 15), (54, 15), (13, 3), (44, 3)):
        g.box(u, y - 1, 3, u + 1, y, 4, "metal.light")
    # the springs it hangs on
    for u in (11, 43):
        for k in range(2):
            g.box(u - 1 + k, 28 + k, 4, u + 3 + k, 29 + k, 6, "metal.light")


def _cloud(g, balls, lit, mid, dark):
    """1-stud voxels: a few fat puffs, lit tops, a flat dark belly."""
    for u, y, z, r in balls:
        g.ellipsoid(u, y, z, r, r * 0.86, r * 0.95, mid)
    top = g.exposed_top()
    g.paint(top & (g.Y >= 3), lit); g.paint(g.Y < 1, dark)


def cloudl(g):
    _cloud(g, ((4, 2.6, 4, 3.6), (9, 4.0, 4.4, 4.8), (14, 3.2, 3.8, 4.3), (18, 2.2, 4, 2.9)), "cloud", "cloud_grey", "cloud_dark")


def cloudr(g):
    _cloud(g, ((3.5, 2.2, 4, 3.2), (8.5, 3.6, 4, 4.5), (13, 2.6, 4, 3.7)), "cloud_grey", "cloud_dark", "roof")


def lit(g):
    # the same letters in light: shown for the blink of the strike, a hair in front of the painted ones
    c = canvas(g)
    for t, u, y in (("THUNDER", 5, 17), ("HEAD", 15, 5)):
        put(c, mask(t), u, y)
    slab(g, c, 0, 1, "glow")


def charge(g):
    g.box(0, 0, 2, 10, 4, 8, "glow"); g.box(2, 0, 0, 8, 4, 10, "glow"); g.box(3, 0, 3, 7, 4, 7, None)


def bolt(g):
    rows = ["......YYYYYY", ".....YYYYYY.", "....YYYYYY..", "...YYYYYY...", "..YYYYYY....", ".YYYYYYYYYY.", "YYYYYYYYYY..", ".....YYYYY..", "....YYYYY...", "...YYYY.....", "..YYYY......", "..YY........"]
    m = canvas(g)
    for r, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch == "Y":
                m[i, 22 - 2 * r:24 - 2 * r] = True
    slab(g, m, 0, 2, "glow")


def cups(g):
    g.box(6, 0, 6, 8, 5, 8, "accent")
    for a, b, c, d in ((1, 6, 13, 8), (6, 1, 8, 13)):
        g.box(a, 2, b, c, 3, d, "metal.light")
    for u, z, r in ((0, 5, "accent"), (10, 5, "accent"), (5, 0, "snow"), (5, 10, "snow")):
        g.box(u, 0, z, u + 4, 5, z + 4, r); g.box(u + 1, 4, z + 1, u + 3, 5, z + 3, "ink")


def build(g, ctx):
    globals()[ctx.params["variant"].lower()](g)
    finish(g)
