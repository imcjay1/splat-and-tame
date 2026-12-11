"""Grass ground tile: the walkable fill between cliff edges. Sides are closed (dropped) because neighbouring tiles
hide them; the top has wrapped colour patches so a field of tiles shows no seam, plus a few tufts and flowers."""
from voxkit import noise

META = {
    "name": "GrassTile",
    "category": "tile",
    "tags": ["ground", "walkable", "tileable"],
    "island": "any",
    "islands": ["meadow", "candy", "crystal", "storm", "meadow_autumn"],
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
    # wrapped patches (period = tile) so the pattern continues across neighbouring tiles
    g.patches(top, "grass.light", scale=7, threshold=0.64, period=T)
    g.patches(top, "grass.shade", scale=9, threshold=0.70, seed=4, period=T)
    rng = ctx.rng
    # tufts: 1x1 or 1x2 grass blades one or two voxels tall, kept off the tile border so seams stay clean
    for _ in range(14):
        x, z = rng.integers(2, T - 2, 2)
        h = int(rng.integers(1, 3))
        g.box(x, 4, z, x + 1, 4 + h, z + 1, "grass.light" if h == 2 else "grass")
        if rng.random() < 0.5:
            g.box(x + 1, 4, z, x + 2, 5, z + 1, "grass.shade")
    # a few flowers: stem plus a 1-voxel bloom
    for _ in range(4):
        x, z = rng.integers(3, T - 3, 2)
        g.box(x, 4, z, x + 1, 5, z + 1, "leaf.shade")
        g.box(x, 5, z, x + 1, 6, z + 1, "flower_a" if rng.random() < 0.6 else "flower_b")
