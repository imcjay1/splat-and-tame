"""Rock candy and sugar crystals: clusters of faceted pastel crystals with pointed tips. Cluster = 10 studs wide,
up to 17 tall (variants A pink, B lilac with lemon, C mint). Base = the wide crystal heap at the foot of the
Sugarloaf Spire (28 studs across, 20 tall; variants A pink and white, B lilac and mint). Anchor = base centre."""
from _helpers_candy import *

CLUSTERS = [  # (x, z, radius, height, role index)
    (10, 10, 3, 24, 0), (16, 12, 2, 16, 1), (5, 13, 2, 14, 2), (13, 4, 2, 13, 1), (18, 5, 2, 9, 0), (4, 5, 2, 10, 0),
    (10, 17, 2, 10, 2)]
BASE = [(28, 28, 6, 40, 0), (16, 22, 4, 28, 1), (40, 24, 4, 24, 2), (22, 38, 4, 22, 0), (34, 40, 4, 26, 1),
        (10, 36, 3, 15, 2), (46, 38, 3, 14, 0), (28, 16, 3, 18, 2), (46, 20, 2, 11, 1), (6, 22, 2, 13, 0), (30, 46, 3, 12, 1)]
LOOKS = {"Cluster_A": [PINK, lt(PINK), CREAM], "Cluster_B": [LILAC, LEMON, lt(LILAC)], "Cluster_C": [MINT, lt(MINT), CREAM],
         "Base_A": [PINK, CREAM, lt(PINK)], "Base_B": [LILAC, MINT, lt(LILAC)]}

META = {
    "name": "RockCandy",
    "category": "rock",
    "tags": ["candy", "rock", "decor", "solid"],
    "island": "candy",
    "islands": ["candy"],
    "size": lambda p, tile: ((22, 26, 22) if p["kind"] == "Cluster" else (56, 42, 56)),
    "variants": {f"{k}_{c}": {"kind": k, "look": f"{k}_{c}"} for k, cs in (("Cluster", "ABC"), ("Base", "AB")) for c in cs},
}


def crystal(g, x, z, r, h, role, lean=0):
    """Faceted spire: a chamfered prism with a lighter facet down one side and a pointed, stepped tip.
    r = half width in voxels, h = total height. `lean` shifts the tip sideways by that many voxels."""
    tip = min(h // 2, r + 1)
    shaft = h - tip
    g.chamfer_box(x - r, 0, z - r, x + r, shaft, z + r, role, corner=1 if r > 1 else 0)
    w = r
    y = shaft
    k = 0
    while y < h:
        seg = 1
        ww = max(1, w - k)
        ox = int(round(lean * (y - shaft) / max(1, tip)))
        g.chamfer_box(x - ww + ox, y, z - ww, x + ww + ox, min(h, y + seg), z + ww, role, corner=0)
        y += seg
        k += 1
    # facet: the +X side of the shaft is the lighter face, the front (-Z) the mid face
    m = g.is_(role)
    g.paint(m & (g.X >= x + r - 1) & (g.X < x + r) & (g.Y < shaft), lt(role))


def build(g, ctx):
    W, H, D = g.shape
    kind = ctx.params["kind"]
    roles = LOOKS[ctx.params["look"]]
    spec = CLUSTERS if kind == "Cluster" else BASE
    for (x, z, r, h, i) in spec:
        crystal(g, x, z, r, h, roles[i % len(roles)], lean=(1 if i == 1 else -1 if i == 2 else 0) * (r // 2))
    for role in set(roles):
        m = g.is_(role)
        g.paint(g.exposed_top() & m, lt(role))
        speckle_light(g, m, role, 0.08, seed=6)
        g.paint(m & (g.Y < 2), sh(role))
    # sugar bed: a cream crust at the foot with sprinkles
    bed = np.zeros(g.shape, bool)
    for (x, z, r, h, i) in spec:
        bed |= ((g.X + 0.5 - x) ** 2 + (g.Z + 0.5 - z) ** 2 <= (r + 2.5) ** 2) & (g.Y == 0)
    g.fill(bed & ~g.solid, CREAM)
    sprinkles(g, bed, [PINK, MINT, LEMON, LILAC], chance=0.06)
