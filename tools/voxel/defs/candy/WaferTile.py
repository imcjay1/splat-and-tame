"""Wafer tile: a walkable waffle-topped slab with a cream filling stripe, the Wafer Walk terraces. 16 studs square,
2 studs high; the sides are closed so tiles butt together and the 4-voxel waffle grid runs on across the seams.
Variants A pink filling, B chocolate, C mint. Anchor = tile centre; walkable top at 8 voxels."""
from _helpers_candy import *

META = {
    "name": "C_WaferTile",
    "category": "tile",
    "tags": ["candy", "ground", "walkable", "tileable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (32, 10, 32),
    "ground_y": 8,
    "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (2, 2),
    "variants": {"A": {"fill": PINK}, "B": {"fill": CHOC}, "C": {"fill": MINT}},
}


def build(g, ctx):
    W, H, D = g.shape
    fill = ctx.params["fill"]
    g.box(0, 0, 0, W, 3, D, WAFER)
    g.box(0, 3, 0, W, 5, D, fill)
    g.box(0, 5, 0, W, 8, D, WAFER)
    g.paint(g.is_(WAFER) & (g.Y < 3), sh(WAFER))
    top = g.Y == 7
    grid = ((g.X % 4 == 0) | (g.Z % 4 == 0))
    g.paint(top & grid, sh(WAFER))
    g.paint(top & ~grid, lt(WAFER))
    # a few crumbs and a worn square, wrapped so the pattern matches the neighbour
    g.patches(top & ~grid, WAFER, scale=8, threshold=0.6, period=W)
    g.paint(g.is_(WAFER) & (g.Y.astype(int) % 2 == 0) & (g.Y > 4) & (g.Y < 7) & ((g.X % 4 == 0) | (g.Z % 4 == 0)), sh(WAFER))
