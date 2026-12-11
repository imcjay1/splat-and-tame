"""Donut arch: a giant glazed donut standing on its edge, half buried, wide enough to walk through (15 studs across the
hole). Front is -Z. Variants A pink glaze, B chocolate glaze, C mint glaze. Anchor = base centre of the opening."""
from _helpers_candy import *

GLAZE = {"A": (ICING, [MINT, LEMON, LILAC, CREAM]), "B": (CHOC, [PINK, CREAM, MINT, LEMON]),
         "C": (lt(MINT), [PINK, LEMON, LILAC, CREAM])}

META = {
    "name": "C_DonutArch",
    "category": "gate",
    "tags": ["candy", "arch", "landmark", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (52, 28, 18),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    glaze, sprk = GLAZE[ctx.params["variant"]]
    cx, cz = W // 2, D // 2
    Rc, rt = 18.0, 8.0                              # ring radius, tube radius
    dx, dy = g.X + 0.5 - cx, g.Y + 0.5
    d = np.sqrt(dx * dx + dy * dy)
    dz = g.Z + 0.5 - cz
    tube = ((d - Rc) ** 2 + dz ** 2 <= rt * rt) & (g.Y >= 0)
    g.fill(tube, BISCUIT)
    # baked dough: darker underside toward the back and the tube's rim
    g.paint(g.is_(BISCUIT) & (dz > 2.5), sh(BISCUIT))
    # glaze: the front face of the tube, its edge wobbling round the ring so dough shows at the rims
    ang = np.arctan2(dy, dx)
    wave = 1.1 * np.sin(ang * 9) + 0.8 * np.sin(ang * 17 + 1)
    glz = tube & (dz < -1.0) & (np.abs(d - Rc) < rt * 0.80 + wave * 0.7)
    g.fill(glz, glaze)
    g.paint(g.is_(glaze) & (np.abs(d - Rc) < 3.0) & (dz < -4.5), lt(glaze))
    sprinkle_front(g, g.is_(glaze) | g.is_(lt(glaze)), sprk, chance=0.045, length=2)
    # feet: the arch stands in a cream sugar bank so it does not look cut off
    for sx in (-1, 1):
        fx = cx + sx * Rc
        disc(g, fx, cz, 9, 0, 1, CREAM)
        disc(g, fx, cz, 7, 1, 2, CREAM)
    sprinkles(g, g.is_(CREAM) & (g.Y < 2), [PINK, MINT, LEMON], chance=0.08)
