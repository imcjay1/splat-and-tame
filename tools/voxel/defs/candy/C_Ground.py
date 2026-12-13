"""Candy ground tops: walkable ground tiles that read as sweets, not lawn. Same section as T_Ground_Flat (soil under a
2-voxel top, walkable top at 8 voxels = 4 studs, all four sides closed) so they sit in the same terrain grid. 16 studs
(32 voxels) and 32 studs (64). Styles: Wafer (waffle grid), Cookie (round biscuits with chocolate chips), Icing (soft
piped waves), Licorice (dark twisted-rope ground), Sprinkle (lawn with scattered sprinkles). Variants A and B.
READABILITY: the top is painted only from the grass ramp (grass, grass.light, grass.shade, grass.dark), which the palette
builder keeps in the creature-readability L* band; pale sweet colours are limited to a few percent of top cells."""
from _helpers_candy import *

STYLES = ("Wafer", "Cookie", "Icing", "Licorice", "Sprinkle")

META = {
    "name": "C_Ground",
    "category": "tile",
    "tags": ["candy", "ground", "walkable", "tileable"],
    "island": "candy",
    "islands": ISLANDS,
    "size": lambda p, tile: (p["n"], 8, p["n"]),
    "ground_y": 8,
    "texture": "unique",   # (ground5b) never the shared area atlas: its swatches have no gutter, so far-off tile edges bled into the next swatch
    "closed": ["+x", "-x", "+z", "-z"],
    "budget": 2400,
    "variants": {f"{s}_{n // 2}_{v}": {"style": s, "n": n, "v": v} for s in STYLES for n in (32, 64) for v in ("ABC" if s in ("Sprinkle", "Licorice") else "AB")},
}


def per_dist(g, cx, cz, n):
    """Distance to (cx, cz) with the tile wrapped, so patterns repeat seamlessly across tile edges."""
    dx = np.abs(g.X[:, 0, :] + 0.5 - cx); dx = np.minimum(dx, n - dx)
    dz = np.abs(g.Z[:, 0, :] + 0.5 - cz); dz = np.minimum(dz, n - dz)
    return np.sqrt(dx * dx + dz * dz)


def build(g, ctx):
    p = ctx.params
    n, st, v = p["n"], p["style"], p["v"]
    g.box(0, 0, 0, n, 6, n, "soil")
    g.box(0, 0, 0, n, 2, n, "soil.shade")
    g.box(0, 6, 0, n, 8, n, "grass")
    X, Z = g.X[:, 0, :], g.Z[:, 0, :]
    top = g.Y == 7
    def col(m2):                        # a 2D (x, z) mask to the top voxel layer
        return np.broadcast_to(m2[:, None, :], g.shape) & top
    if st == "Wafer":
        cell = 8 if v == "A" else 10 if n == 32 and False else 8
        ix, iz = (X % cell), (Z % cell)
        dent = (ix >= 2) & (ix < cell - 1) & (iz >= 2) & (iz < cell - 1) if v == "A" else (ix >= 1) & (ix < cell - 1) & (iz >= 1) & (iz < cell - 1)
        g.fill(col(dent), None)
        g.paint(col(~dent), "grass.light")
        g.paint(g.solid & (g.Y == 6) & np.broadcast_to(dent[:, None, :], g.shape), "grass.shade")
        g.speckle(col(~dent), "grass", 0.12, seed=3)
    elif st == "Cookie":
        sc = n / 32.0                                       # the 32-stud tile gets biscuits twice the size
        inside = np.zeros(X.shape, bool); ring_ = np.zeros(X.shape, bool)
        sp = 16.0 * sc
        for a in range(int(n / sp)):
            for b in range(int(n / sp)):
                for (ox, oz) in ((8, 8), (16, 16)) if v == "A" else ((8, 16), (16, 8)):
                    d = per_dist(g, a * sp + ox * sc, b * sp + oz * sc, n)
                    inside |= d <= 5.6 * sc
                    ring_ |= (d <= 5.6 * sc) & (d > 4.2 * sc)
        g.fill(col(~inside), None)
        g.paint(g.solid & (g.Y == 6) & np.broadcast_to((~inside)[:, None, :], g.shape), "grass.dark")
        g.paint(col(ring_), "grass.light")
        chips = col(inside & ~ring_) & (noise.hash3(g.X, g.Y, g.Z, g.seed + 5) < 0.025)
        g.paint(chips, "grass.dark")
    elif st == "Icing":
        two_pi = 2 * np.pi
        f = 2 if n == 32 else 4
        u = np.sin(two_pi * f * X / n + 1.8 * np.sin(two_pi * Z / n * (1 if v == "A" else 2)))
        low = u < -0.2
        g.fill(col(low), None)
        g.paint(col(~low & (u > 0.55)), "grass.light")
        g.paint(g.solid & (g.Y == 6) & np.broadcast_to(low[:, None, :], g.shape), "grass.shade")
        sprinkles(g, g.is_any("grass", "grass.light") & top, [PINK, MINT, LEMON, LILAC], chance=0.02, seed=2)
    elif st == "Licorice":
        band = ((X + Z) // 4) % 2 == 0 if v == "A" else ((X - Z) // 4) % 2 == 0
        g.paint(col(band), "ink")
        g.paint(col(~band), "grass.dark")
        groove = (X % 16 == 0) | (Z % 16 == 0)
        g.paint(col(groove), "grass.shade")
        g.paint(g.solid & (g.Y == 6), "grass.dark")
    else:                                                    # Sprinkle patch
        patch = noise.value3d(g.shape, 6.0, g.seed + 3, octaves=2)
        g.paint(top & (patch > 0.6), "grass.light")
        g.paint(top & (patch < 0.25), "grass.shade")
        sprinkles(g, top, [PINK, MINT, LEMON, LILAC, CREAM, ORANGE], chance=0.04 if v == "A" else 0.08, seed=7)
        g.speckle(top, "grass.light", 0.06, seed=9)
    # (pass 5) second texture layer: soft spots, a broad tone, worn streaks and sprinkle clusters break the repeat
    if st in ("Sprinkle", "Licorice"):
        from voxkit import shapes as _sh
        _sh.ground_decals(g, top & g.is_any("grass", "grass.light", "grass.shade", "grass.dark"),
                          "grass.shade" if st == "Licorice" else "grass.dark", None if st == "Licorice" else "grass.light",
                          seed=ord(v), worn_role="grass.shade" if st == "Sprinkle" else None,
                          cluster_roles=(PINK, MINT, LEMON) if st == "Sprinkle" else ())
