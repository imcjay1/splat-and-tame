"""Candy ground accents: flat 16-stud tiles painted like sweets (cookie biscuits, icing swirls, humbug stripes, picnic
checks, sprinkle drifts). Same section as C_Ground_Sprinkle_16 (soil under a 2-voxel top, walkable top at 8 voxels, all
sides closed) and, like it, painted only (no carving), so each tile is 4 triangles and the lawn can carry many of them.
Pale sweet colours stay on a minority of cells (creature readability); the base is the grass ramp. Variants A and B."""
from _helpers_candy import *

STYLES = ("Cookie", "Icing", "Humbug", "Picnic", "Drift")

META = {
    "name": "C_GroundAccent",
    "category": "tile",
    "tags": ["candy", "ground", "walkable", "tileable"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (32, 8, 32),
    "ground_y": 8,
    "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2),
    "budget": 200,
    "variants": {f"{s}_{v}": {"style": s, "v": v} for s in STYLES for v in "AB"},
}


def wrap(a, c, n):
    d = np.abs(a - c)
    return np.minimum(d, n - d)


def build(g, ctx):
    st, v = ctx.params["style"], ctx.params["v"]
    n = 32
    g.box(0, 0, 0, n, 6, n, "soil")
    g.box(0, 0, 0, n, 2, n, "soil.shade")
    g.box(0, 6, 0, n, 8, n, "grass")
    X, Z = g.X[:, 0, :] + 0.5, g.Z[:, 0, :] + 0.5
    top = g.Y == 7

    def col(m2):
        return np.broadcast_to(m2[:, None, :], g.shape) & top
    if st == "Cookie":
        centres = ((8, 8), (24, 24)) if v == "A" else ((8, 24), (24, 8))
        inside = np.zeros(X.shape, bool)
        rim = np.zeros(X.shape, bool)
        for cx, cz in centres:
            d = np.hypot(wrap(X, cx, n), wrap(Z, cz, n))
            inside |= d <= 7.5
            rim |= (d <= 7.5) & (d > 5.8)
        g.paint(col(inside), "soil")
        g.paint(col(rim), "soil.dark")
        g.paint(col(inside & ~rim) & (noise.hash3(g.X, g.Y, g.Z, g.seed + 5) < 0.06), "choc")
        g.paint(col(~inside), "grass.shade")
        g.paint(col(~inside) & (noise.hash3(g.X, g.Y, g.Z, g.seed + 6) < 0.2), "grass.dark")
    elif st == "Icing":
        u = np.sin(2 * np.pi * 2 * X / n + 1.8 * np.sin(2 * np.pi * Z / n * (1 if v == "A" else 2)))
        g.paint(col(u > 0.35), "leaf")
        g.paint(col(u > 0.8), "trim")
        g.paint(col(u < -0.5), "grass.shade")
        sprinkles(g, top, [PINK, MINT, LEMON, LILAC], chance=0.035, seed=4)
    elif st == "Humbug":
        k = (X + Z) if v == "A" else (X - Z)
        band = (k // 6) % 3
        g.paint(col(band == 0), "grass.light")
        g.paint(col(band == 1), "grass")
        g.paint(col(band == 2), "grass.shade")
        g.paint(col((k % 18) < 2), "trim")
    elif st == "Picnic":
        sq = 8 if v == "A" else 4
        chk = ((X // sq).astype(int) + (Z // sq).astype(int)) % 2 == 0
        g.paint(col(chk), "grass.light")
        g.paint(col(~chk), "grass.shade")
        g.paint(col((X % 16 < 1.5) | (Z % 16 < 1.5)), "trim")
    else:                                                     # Drift: dense sprinkles on a lighter lawn
        patch = noise.value3d(g.shape, 5.0, g.seed + 11, octaves=2)
        g.paint(top & (patch > 0.45), "grass.light")
        sprinkles(g, top, [PINK, MINT, LEMON, LILAC, CREAM, ORANGE], chance=0.11 if v == "A" else 0.16, seed=13)
