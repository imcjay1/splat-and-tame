"""Wafer tile: a walkable waffle-topped slab with a cream filling stripe, the Wafer Walk terraces. 16 studs square,
2 studs high; the sides are closed so tiles butt together and the 4-voxel waffle grid runs on across the seams.
Variants A pink filling, B chocolate, C mint. Anchor = tile centre; walkable top at 8 voxels."""
from _helpers_candy import *

META = {
    "name": "C_WaferTile",
    "category": "tile",
    "tags": ["candy", "ground", "walkable", "tileable"],
    "island": "candy",
    "islands": ISLANDS,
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
    # (overlay6) the hard regular waffle grid read as graph paper from the hub: the dents are now broken lines (some
    # segments missing), every square takes its own tone, and a second layer (soft spots, a broad tone, worn streaks)
    # breaks the repeat. Patterns still wrap at the tile edge so neighbours match.
    cell = noise.hash3(g.X // 4, g.Y * 0, g.Z // 4, g.seed + 3)
    seg = noise.hash3(g.X // 2, g.Y * 0, g.Z // 2, g.seed + 4) < 0.55
    g.paint(top & grid & seg, sh(WAFER))
    g.paint(top & ~grid, WAFER)
    g.paint(top & ~grid & (cell < 0.3), lt(WAFER))
    g.paint(top & ~grid & (cell > 0.8), sh(WAFER))
    # a few crumbs and a worn square, wrapped so the pattern matches the neighbour
    g.patches(top & ~grid, lt(WAFER), scale=8, threshold=0.62, period=W)
    from voxkit import shapes as _sh
    _sh.ground_decals(g, top, sh(WAFER), lt(WAFER), seed=ord(ctx.params.get("variant", "A")))
    g.paint(g.is_(WAFER) & (g.Y.astype(int) % 2 == 0) & (g.Y > 4) & (g.Y < 7) & ((g.X % 4 == 0) | (g.Z % 4 == 0)), sh(WAFER))
