"""S_Candy_*: the SUGAR SHELF sign: a biscuit shelf with the word SHELF iced on its front. The five letters of SUGAR
are marshmallows standing on it, a cherry hops along them, a cup of icing at each end swallows it and hands it back.
Moving: Letter pieces, Cherry, Drop with its String, two lollipop wheels (Pop)."""
from _sign import art, canvas, disc, finish, grow, lettering, mask, put, slab

M = {"tags": ["sign", "exempt-span", "floating"], "collision": "none", "palettes": ["candy_a"]}
_L = {"meta": {"size": (10, 12, 6), "budget": 260}}
META = {"name": "S_Candy", "size": (64, 28, 14), "budget": 2200, **M, "variants": {
    "Sign": {}, **{f"Letter{c}": dict(_L, ch=c) for c in "SUGAR"},
    "Cherry": {"meta": {"size": (10, 11, 8), "budget": 420, "texture": "unique"}},
    "Drop": {"meta": {"size": (4, 5, 4), "budget": 80}},
    "String": {"meta": {"size": (2, 8, 2), "budget": 40}},
    "Pop": {"meta": {"size": (12, 12, 4), "budget": 420}}}}


def sign(g):
    # candy-cane arms back to the arch
    for u in (14, 46):
        for z in range(8, 14):
            g.box(u, 9, z, u + 4, 13, z + 1, "jelly" if (z // 2) % 2 else "snow")
    # the shelf: biscuit, cream, biscuit, with icing running over the front edge
    g.box(1, 14, 1, 63, 18, 13, "wood")
    g.box(1, 15, 1, 63, 17, 13, "trim")
    g.box(1, 14, 1, 63, 15, 13, "wood.shade")
    g.box(1, 17, 1, 63, 18, 13, "jelly.light")
    drip = [1, 1, 2, 3, 2, 1, 1, 2, 2, 1, 3, 4, 3, 1, 1, 2]
    for u in range(1, 63):
        n = 1 + drip[(u * 5 // 3) % 16]
        g.box(u, 18 - n, 0, u + 1, 18, 1, "jelly.light")
    lettering(g, [("SHELF", 15, 3)], z=2, fill="trim", lit="snow", low="leaf", edge="jelly", edge_lit="jelly.light", depth=(2, 2, 3))
    # sprinkles on the pink edge
    for i, u in enumerate(range(13, 52, 5)):
        g.box(u, 1 if i % 2 else 13, 4, u + 2, 2 if i % 2 else 14, 5, ("accent", "cloth", "jelly_blue")[i % 3])
    # a cupcake at each end: pleated case, two swirls of icing with a hole the cherry drops through
    for u in (1, 53):
        for i in range(10):
            g.box(u + i, 18, 2 + (i % 2), u + i + 1, 22, 12 - (i % 2), "accent2" if i % 2 else "snow")
        g.box(u, 21, 1, u + 10, 22, 13, "jelly.light")
        g.chamfer_box(u, 22, 1, u + 10, 24, 13, "jelly", corner=2); g.chamfer_box(u + 1, 24, 2, u + 9, 26, 12, "jelly.light", corner=2)
        for a, y, z, r in ((1, 22, 0, "cloth"), (6, 23, 0, "accent"), (4, 24, 1, "snow"), (8, 22, 0, "jelly_blue")):
            g.box(u + a, y, z + 1, u + a + 1, y + 1, z + 2, r)


def letter(g, ch):
    m = put(canvas(g), mask(ch), 2, 1)
    hi, lo = m.copy(), m.copy()
    hi[:, :8] = False; lo[:, 3:] = False
    slab(g, hi, 0, 2, "snow"); slab(g, lo, 0, 2, "leaf"); slab(g, m, 0, 2, "trim")
    ink = grow(m, 1, round_=False)
    slab(g, ink, 1, 5, "ink")
    slab(g, m, 4, 6, "leaf")


def cherry(g):
    g.ellipsoid(4, 3.6, 4, 4.1, 3.7, 4.1, "berry")
    g.paint((g.Y >= 5) & g.is_("berry"), "berry.light"); g.paint((g.Y < 1) & g.is_("berry"), "berry.shade")
    g.box(1, 5, 0, 3, 6, 2, "snow")
    for u in (2, 5):
        g.box(u, 3, 0, u + 1, 5, 1, "ink")
    g.box(3, 2, 0, 5, 3, 1, "ink")
    g.box(4, 7, 3, 5, 10, 4, "jelly_lime"); g.box(5, 9, 3, 6, 11, 4, "jelly_lime"); g.box(6, 9, 2, 9, 11, 5, "jelly_lime"); g.box(6, 9, 2, 8, 10, 3, "jelly_lime.shade")


def drop(g):
    g.chamfer_box(0, 0, 0, 4, 4, 4, "jelly.light", corner=1, bottom=1)
    g.box(1, 4, 1, 3, 5, 3, "jelly.light")
    g.set(0, 2, 1, "snow")


def string(g):
    g.box(0, 0, 0, 2, 8, 2, "jelly.light")


def pop(g):
    disc(g, 6, 6, 6.1, 1, 3, "ink")
    d = disc(g, 6, 6, 5.1, 0, 4, "snow")
    import numpy as np
    uu, yy = np.meshgrid(np.arange(g.W) + 0.5 - 6, np.arange(g.H) + 0.5 - 6, indexing="ij")
    r, a = np.hypot(uu, yy), np.arctan2(yy, uu)
    sw = ((a / (2 * np.pi) * 4 + r / 5.0) % 1) < 0.5
    for z in range(4):
        cur = g.data[:, :, z]
        cur[d & sw] = g.role("jelly")


def build(g, ctx):
    v = ctx.params["variant"]
    if v.startswith("Letter"):
        letter(g, ctx.params["ch"])
    else:
        globals()[v.lower()](g)
    finish(g)
