"""Chocolate canyon wall: layered cocoa strata (dark, milk, caramel, with thin cream filling lines) and square bar
grooves on the face, a jagged front edge and a cocoa-dusted crest. 16 studs long and chains along X (ends closed
and wrapped). Front (-Z) is the canyon face. Variants A 20 studs tall, B 14 tall, C 20 tall with a stepped notch.
Anchor = base centre."""
from _helpers_candy import *

META = {
    "name": "C_ChocCanyonWall",
    "category": "cliff",
    "tags": ["candy", "wall", "cliff", "solid", "tileable"],
    "island": "candy",
    "islands": ["candy_a", "candy_b", "candy_c", "candy_d", "candy_e"],
    "size": lambda p, tile: (32, p["h"], 14),
    "closed": ["+x", "-x"],
    "preview_tile": (3, 1),
    "variants": {"A": {"h": 40}, "B": {"h": 28}, "C": {"h": 40, "notch": 1}},
}


def build(g, ctx):
    W, H, D = g.shape
    # front edge jags in and out by up to 3 voxels, wrapped so neighbours match
    n = noise.value2d(W, H, 4.0, g.seed + 3, period=None)
    fz = (noise.value2d(W, 1, 5.0, g.seed + 8, period=W)[:, 0] * 4).astype(int)
    for x in range(W):
        g.box(x, 0, int(fz[x]), x + 1, H, D, MILK)
    if ctx.params.get("notch"):
        for i, (xa, xb, ya) in enumerate(((10, 22, H - 12), (13, 19, H - 20))):
            g.box(xa, ya, 0, xb, H, 6 + i * 2, None)
    # layered strata: bands of body colour with one-voxel cream filling lines between
    bands = [(5, CHOC), (6, CREAM), (11, MILK), (16, CHOC), (17, CREAM), (23, CARAMEL), (28, MILK), (29, CREAM), (34, CHOC), (999, MILK)]
    g.strata(bands, wobble=1, under=(MILK,), scale=7, period=W)
    top = g.exposed_top()
    g.paint(top, lt(MILK))
    # bar grooves on the face: vertical lines every 8 and horizontal every 8 up the front-most cells
    front = g.exposed_side() & (g.Z < 5)
    g.paint(front & ((g.X % 8) == 0) & ~g.is_(CREAM), sh(CHOC))
    g.paint(g.solid & ~g.is_(CREAM) & (g.Z < 4) & ((g.X % 8) == 4) & (g.Y % 2 == 0), lt(MILK) if False else sh(MILK))
    # cocoa dust on the crest: pale flecks
    g.speckle(top, CREAM, 0.12, seed=2)
    g.speckle(g.is_any(MILK, CHOC) & g.exposed_side(), lt(MILK), 0.04, seed=3)
