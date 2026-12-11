"""Caramel dune: a smooth rippled mound of caramel with sugar-crystal sparkle, for the Caramel Dunes. Variants A a
round dune (24 x 20 studs, 7 tall), B a long ridge, C a crescent dune with its horns toward the front (-Z).
Anchor = base centre."""
from _helpers_candy import *

META = {
    "name": "C_CaramelDune",
    "category": "cliff",
    "tags": ["candy", "dune", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (56, 18, 48),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    X, Z = np.meshgrid(np.arange(W) + 0.5, np.arange(D) + 0.5, indexing="ij")
    cx, cz = W / 2, D / 2
    if v == "A":
        d = np.sqrt(((X - cx) / 26) ** 2 + ((Z - cz) / 22) ** 2)
        h = 16 * np.clip(1 - d ** 1.7, 0, 1)
    elif v == "B":
        d = np.sqrt(((X - cx) / 27) ** 2 + ((Z - cz) / 11) ** 2)
        h = 15 * np.clip(1 - d ** 1.5, 0, 1) * (0.85 + 0.15 * np.cos((X - cx) / 9))
    else:
        # crescent: a ring segment centred behind, horns point to -Z
        zz = Z - (cz + 12)
        r = np.sqrt(((X - cx) / 1.0) ** 2 + zz ** 2)
        ring = np.clip(1 - ((r - 20) / 8.5) ** 2, 0, 1)
        h = 15 * ring * np.clip(1 - ((Z - cz - 8) / 28) ** 2, 0, 1) ** 0.5 * np.clip((zz + 16) / 8, 0, 1)
    # whole-stud terraces: coarse steps keep the silhouette chunky and the triangles low
    h = np.round(np.clip(h, 0, H) / 2).astype(int) * 2
    h[h < (6 if v == 'C' else 2)] = 0
    g.heightfield(h, CARAMEL)
    top = g.exposed_top()
    g.paint(top, lt(CARAMEL))
    g.paint(g.exposed_side() & ~top, CARAMEL)
    g.paint(g.solid & (g.Y < 2), sh(CARAMEL))
    g.paint(g.exposed_side() & (g.Y % 4 == 2), BISCUIT)
    g.speckle(top, CREAM, 0.07, seed=5)
