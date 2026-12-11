"""Lemonade fountain, the Lemonade Lagoon set-piece: a two-tier fountain with a striped stem, frilled sugar basins
full of fizzy lemonade (Glass), arcs of falling drops and a giant lemon with a mint leaf on top. 18 studs across,
27 tall. Variants A lemonade, B pink lemonade (opaque, no Glass). Anchor = base centre."""
from _helpers_candy import *

META = {
    "name": "C_LemonadeFountain",
    "category": "building",
    "tags": ["candy", "setpiece", "fountain", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (38, 58, 38),
    "budget": 6000,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    c = W // 2
    liquid = JELLY if v == "A" else lt(PINK)
    basin = MINT if v == "A" else LILAC
    # lower basin: rim ring over a stepped bowl, liquid inside
    g.stepped_frustum(c, c, 14, 18, 0, 6, basin)
    ring(g, c, c, 18.5, 16, 6, 8, CREAM)
    g.cylinder(c, c, 16, 5, 7, liquid)
    # stem: striped column
    stem = g.cylinder(c, c, 4, 7, 26, CREAM)
    g.paint(stem & (((g.Y // 3) % 2) == 1), lt(PINK))
    # upper basin
    g.stepped_frustum(c, c, 6, 11, 26, 30, basin)
    ring(g, c, c, 11.5, 9, 30, 32, CREAM)
    g.cylinder(c, c, 9, 29, 31, liquid)
    # upper stem and the giant lemon
    g.cylinder(c, c, 2, 31, 38, CREAM)
    ball(g, c, 44, c, 6.5, LEMON, sy=1.0, sx=1.0, sz=1.0)
    g.box(c + 6, 43, c - 1, c + 9, 46, c + 1, LEMON)                  # the lemon's nub
    g.paint(g.exposed_top() & g.is_(LEMON), lt(LEMON))
    g.paint(g.is_(LEMON) & (g.Y < 40), sh(LEMON))
    g.box(c - 3, 50, c, c + 3, 51, c + 1, MINT)                        # leaf
    g.box(c - 1, 51, c, c + 3, 52, c + 1, lt(MINT))
    # arcs of falling drops from the upper basin to the lower: four parabolas, drops 2 voxels
    for k in range(8):
        a = k * np.pi / 4
        for t in range(1, 8):
            rr = 11 + t * 0.9
            y = int(30 - 0.45 * t * t)
            if y < 8:
                break
            x, z = int(c + rr * np.cos(a)), int(c + rr * np.sin(a))
            if t % 2 == 1:
                g.box(x, y, z, x + 2, y + 2, z + 2, liquid)
    g.paint(g.exposed_top() & g.is_(basin), lt(basin))
    g.paint(g.exposed_top() & g.is_(CREAM), lt(CREAM))
    sprinkles(g, g.is_(CREAM) | g.is_(lt(CREAM)), [PINK, MINT, LEMON], chance=0.06)
