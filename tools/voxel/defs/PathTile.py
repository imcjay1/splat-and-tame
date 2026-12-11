"""Path tile: a cobbled footpath running front to back (along Z) through a grass tile. Same thickness and groundY
as GrassTile, so it drops into a grass field; the path edges wrap along Z so a line of tiles makes one path.
Rotate 90 degrees for a path along X."""
import numpy as np
from voxkit import noise

META = {
    "name": "PathTile",
    "category": "path",
    "tags": ["ground", "walkable", "tileable", "path"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (tile, 8, tile),
    "ground_y": 4,
    "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2),
}


def build(g, ctx):
    T = g.W
    g.box(0, 0, 0, T, 4, T, "soil")
    g.box(0, 2, 0, T, 4, T, "grass")
    top = g.Y == 3
    g.patches(top, "grass.light", scale=7, threshold=0.64, period=T)
    g.patches(top, "grass.shade", scale=9, threshold=0.70, seed=4, period=T)

    # path half-width wobbles along z (wrapped so tiles in a row line up); centre stays on x = T/2 at the seams
    wob = noise.value2d(T, 1, 6, ctx.seed + 2, period=T)[:, 0]
    half = 5 + np.round((wob - 0.5) * 3).astype(int)  # 4..6 voxels either side
    xc = T // 2
    dx = np.abs(g.X + 0.5 - xc)
    inpath = dx <= half[g.Z]
    # sunk one voxel: walkable path surface is y = 3 (grass at 4 would be a lip, so the grass stays at 4 and the path
    # top is at 3); the soft edge row is a half-step of worn grass
    g.fill(inpath & (g.Y == 3), None)
    g.paint(inpath & (g.Y == 2), "path")
    # cobbles: 3x3 stones offset every other row, each a random tone; the gap lines between them use path.shade
    zz, xx = g.Z, g.X
    row = zz // 3
    col = (xx + (row % 2) * 1) // 3
    r = noise.hash3(col, row, np.zeros_like(col), ctx.seed + 9)
    surf = inpath & (g.Y == 2)
    g.paint(surf & (r < 0.33), "stone")
    g.paint(surf & (r >= 0.33) & (r < 0.66), "path")
    g.paint(surf & (r >= 0.66), "path.light")
    seam = surf & (((xx + (row % 2)) % 3 == 0) | (zz % 3 == 0))
    g.speckle(seam, "path.shade", 0.7, seed=5)
    # worn grass edge
    edge = (dx > half[g.Z]) & (dx <= half[g.Z] + 1) & (g.Y == 3)
    g.speckle(edge, "grass.shade", 0.6, seed=6)
    rng = ctx.rng
    for _ in range(8):
        x = int(rng.integers(1, T - 1))
        zc = int(rng.integers(1, T - 1))
        if abs(x + 0.5 - xc) > half[zc] + 2:
            g.box(x, 4, zc, x + 1, 5, zc + 1, "grass.light")
