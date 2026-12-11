"""Caramel dune: a wind-swept dune with a sharp meandering crest, a long gentle windward slope and a steep slip face,
sugar-crystal sparkle and ripple lines. For the Caramel Dunes. Variants A a swept crest (about 24 studs long, 7 tall),
B a long straight ridge, C a crescent dune with its horns toward the front (-Z). Anchor = base centre."""
from _helpers_candy import *

META = {
    "name": "C_CaramelDune",
    "category": "cliff",
    "tags": ["candy", "dune", "decor", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (56, 18, 48),
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    v = ctx.params["variant"]
    X, Z = np.meshgrid(np.arange(W) + 0.5, np.arange(D) + 0.5, indexing="ij")
    cx, cz = W / 2, D / 2
    if v == "A":
        th = 0.45
        u = (X - cx) * np.cos(th) + (Z - cz) * np.sin(th)
        w = -(X - cx) * np.sin(th) + (Z - cz) * np.cos(th)
        uu = u - 3.5 * np.sin(w / 8.0)                       # meandering crest
        slope = np.where(uu < 0, 20.0, 8.0)                  # gentle windward side, steep slip face
        prof = np.clip(1 - np.abs(uu) / slope, 0, 1) ** 1.05
        env = np.clip(1 - (np.abs(w) / 27.0) ** 2.2, 0, 1) ** 0.6
        h = 17 * prof * env
        ripple_axis = u
    elif v == "B":
        d = np.sqrt(((X - cx) / 27) ** 2 + ((Z - cz) / 11) ** 2)
        h = 15 * np.clip(1 - d ** 1.5, 0, 1) * (0.85 + 0.15 * np.cos((X - cx) / 9))
        ripple_axis = Z - cz
    else:
        zz = Z - (cz + 12)
        r = np.sqrt(((X - cx) / 1.0) ** 2 + zz ** 2)
        ring = np.clip(1 - ((r - 20) / 8.5) ** 2, 0, 1)
        h = 15 * ring * np.clip(1 - ((Z - cz - 8) / 28) ** 2, 0, 1) ** 0.5 * np.clip((zz + 16) / 8, 0, 1)
        ripple_axis = r
    # whole-stud terraces: coarse steps keep the silhouette chunky and the triangles low
    h = np.round(np.clip(h, 0, H) / 2).astype(int) * 2
    h[h < (6 if v == 'C' else 2)] = 0
    g.heightfield(h, CARAMEL)
    top = g.exposed_top()
    g.paint(top, lt(CARAMEL))
    g.paint(g.exposed_side() & ~top, CARAMEL)
    g.paint(g.solid & (g.Y < 2), sh(CARAMEL))
    g.paint(g.exposed_side() & (g.Y % 4 == 2), BISCUIT)
    # wind ripples: alternating bands of the light and base caramel across the top, running along the crest
    rip = (np.floor(ripple_axis / 3.0).astype(int) % 2 == 0)
    g.paint(top & np.broadcast_to(rip[:, None, :], g.shape), CARAMEL)
    g.speckle(top, CREAM, 0.06, seed=5)
