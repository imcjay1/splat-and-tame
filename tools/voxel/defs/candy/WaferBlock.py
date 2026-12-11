"""Wafer block: two waffle-patterned wafer slabs with a filling between, the candy answer to a crate or plinth.
16 x 16 voxels (8 studs) and 5 studs tall. Variants A pink icing filling, B chocolate, C mint. Anchor = base centre."""
from _helpers_candy import *

META = {
    "name": "C_WaferBlock",
    "category": "prop",
    "tags": ["candy", "decor", "solid"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": (16, 10, 16),
    "variants": {"A": {"fill": PINK}, "B": {"fill": CHOC}, "C": {"fill": MINT}},
}


def waffle(g, mask):
    grid = ((g.X % 4 == 0) | (g.Z % 4 == 0)) & g.exposed_top()
    g.paint(mask & grid, sh(WAFER))
    side = g.exposed_side() & ((g.X % 4 == 0) | (g.Z % 4 == 0)) & (g.Y % 2 == 0)
    g.paint(mask & side, sh(WAFER))


def build(g, ctx):
    W, H, D = g.shape
    fill = ctx.params["fill"]
    g.chamfer_box(0, 0, 0, W, 4, D, WAFER, corner=1)
    g.chamfer_box(1, 4, 1, W - 1, 6, D - 1, fill, corner=1)
    g.chamfer_box(0, 6, 0, W, H, D, WAFER, corner=1)
    waf = g.is_(WAFER)
    waffle(g, waf)
    g.paint(g.exposed_top() & waf & ~((g.X % 4 == 0) | (g.Z % 4 == 0)), lt(WAFER))
    # filling squeezes out a touch: one voxel proud in the middle of each face
    for s in range(3, 13, 1):
        pass
    g.paint(g.is_(fill) & (g.Y == 5), lt(fill) if fill != CHOC else MILK)
