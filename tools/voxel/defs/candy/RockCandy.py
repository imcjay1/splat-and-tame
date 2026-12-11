"""Rock candy and sugar crystals: clusters of hexagonal faceted crystals with steep pointed tips, each of its six faces
shaded in turn so they read as cut crystal. Cluster = 10 studs wide, up to 17 tall (variants A pink, B lilac with lemon,
C mint). Base = the wide crystal heap at the foot of the Sugarloaf Spire (28 studs across, 20 tall; variants A pink and
white, B lilac and mint). Anchor = base centre."""
from _helpers_candy import *

CLUSTERS = [  # (x, z, radius, height, role index)
    (10, 10, 3, 24, 0), (16, 12, 2, 16, 1), (5, 13, 2, 14, 2), (13, 4, 2, 13, 1), (18, 5, 2, 9, 0), (4, 5, 2, 10, 0),
    (10, 17, 2, 10, 2)]
BASE = [(28, 28, 6, 40, 0), (16, 22, 4, 28, 1), (40, 24, 4, 24, 2), (22, 38, 4, 22, 0), (34, 40, 4, 26, 1),
        (10, 36, 3, 15, 2), (46, 38, 3, 14, 0), (28, 16, 3, 18, 2), (46, 20, 2, 11, 1), (6, 22, 2, 13, 0), (30, 46, 3, 12, 1)]
LOOKS = {"Cluster_A": [PINK, "leaf", CREAM], "Cluster_B": [LILAC, LEMON, "leaf"], "Cluster_C": [MINT, "leaf", CREAM],
         "Base_A": [PINK, CREAM, "leaf"], "Base_B": [LILAC, MINT, "leaf"]}

META = {
    "name": "C_RockCandy",
    "category": "rock",
    "tags": ["candy", "rock", "decor", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: ((22, 26, 22) if p["kind"] == "Cluster" else (56, 42, 56)),
    "variants": {f"{k}_{c}": {"kind": k, "look": f"{k}_{c}"} for k, cs in (("Cluster", "ABC"), ("Base", "AB")) for c in cs},
}


def crystal(g, x, z, r, h, role, lean=0):
    """Hexagonal prism with a steep hexagonal-pyramid tip. r = circumradius in voxels, h = total height, lean = sideways
    shift of the tip in voxels. Six faces take turns: light, base, shade."""
    tip = max(4, int(r * 2.6))
    shaft = h - tip
    mask = np.zeros(g.shape, bool)
    for y in range(h):
        rr = r if y < shaft else r * (1 - (y - shaft) / (tip + 0.5))
        if rr < 0.6:
            rr = 0.6
        ox = int(round(lean * (y / max(1, h)) ** 2))
        dx, dz = g.X[:, y, :] + 0.5 - (x + ox), g.Z[:, y, :] + 0.5 - z
        # regular hexagon, flat sides facing +-z
        a = rr * 0.866
        hexm = (np.abs(dz) <= a) & (np.abs(dx) * 0.866 + np.abs(dz) * 0.5 <= a)
        mask[:, y, :] = hexm
    g.fill(mask & ~g.solid, role)
    own = mask & g.is_(role)
    ang = np.arctan2(g.Z + 0.5 - z, g.X + 0.5 - x - 0)
    sector = (np.floor((ang + np.pi) / (np.pi / 3)).astype(int)) % 3
    g.paint(own & (sector == 0), lt(role))
    g.paint(own & (sector == 2), sh(role))
    g.paint(own & g.exposed_top() & (g.Y >= shaft), lt(role))


def build(g, ctx):
    W, H, D = g.shape
    kind = ctx.params["kind"]
    roles = LOOKS[ctx.params["look"]]
    spec = CLUSTERS if kind == "Cluster" else BASE
    # tallest and rearmost first so the front crystals overlap them
    for (x, z, r, h, i) in sorted(spec, key=lambda s: -s[1]):
        cxc = W / 2
        crystal(g, x, z, r, h, roles[i % len(roles)], lean=int((x - cxc) / cxc * h * 0.3))
    # sugar bed: a cream crust at the foot with sprinkles
    bed = np.zeros(g.shape, bool)
    for (x, z, r, h, i) in spec:
        bed |= ((g.X + 0.5 - x) ** 2 + (g.Z + 0.5 - z) ** 2 <= (r + 2.5) ** 2) & (g.Y == 0)
    g.fill(bed & ~g.solid, CREAM)
    sprinkles(g, bed, [PINK, MINT, LEMON, LILAC], chance=0.06)
