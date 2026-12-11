"""Icing-drip rim tile (straight): the island edge as a cake side. 16 x 16 studs, walkable top at 14 studs, a flush icing
cap with thick drips running down the front face (-Z) over sponge with a cream filling line, then a stepped taper that ends
exactly 8 studs back like T_Ground_Edge_Straight, so the same underside chunks continue it. Rotate in 90 degree steps.
Variants A and B differ in the drip pattern."""
from _helpers_candy import *

META = {
    "name": "C_Ground_IcingRim",
    "category": "cliff",
    "tags": ["candy", "rim", "walkable", "solid"],
    "island": "candy",
    "islands": ISLANDS,
    "size": (32, 28, 32), "ground_y": 28, "closed": ["+x", "-x", "+z"],
    "budget": 1400,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    W, H, D = g.shape
    # stepped taper: full depth down to y=14, then the face steps back to z=16 at the foot
    for y in range(0, H, 2):
        zf = 0 if y >= 14 else int(round((14 - y) / 14 * 16 / 2)) * 2
        g.box(0, y, zf, W, y + 2, D, "soil")
    g.paint(g.solid & ((g.Y // 2) % 4 == 2), "soil.shade")                  # sponge layers
    g.paint(g.solid & (g.Y >= 13) & (g.Y < 15), CREAM)                      # cream filling line
    g.paint(g.solid & (g.Y < 2), "soil.shade")
    # icing cap: 2 voxels of grass-ramp icing on top, a lip that overhangs the face by a voxel
    g.box(0, H - 2, 0, W, H, D, "grass")
    g.box(0, H - 4, 0, W, H - 2, 2, "grass")
    # drips on the front face: rounded, varied lengths, wrapping the corner-free straight
    rng = ctx.rng
    xs = list(range(2, W - 2, 5 if ctx.params["variant"] == "A" else 6))
    for i, x in enumerate(xs):
        ln = int(rng.integers(5, 12))
        w = 3 if i % 2 == 0 else 2
        g.box(x, H - 4 - ln, 0, x + w, H - 4, 2, "grass")
        g.box(x - 1 if w == 3 else x, H - 5 - ln, 0, x + w + (1 if w == 3 else 0), H - 4 - ln + 1, 2, "grass")
    g.paint(g.is_("grass") & g.exposed_top(), "grass.light")
    g.paint(g.is_("grass") & (g.Z < 2) & (g.Y < H - 2), "grass.shade")
    sprinkles(g, g.is_any("grass", "grass.light") & (g.Y >= H - 2), [PINK, MINT, LEMON, LILAC], chance=0.02, seed=4)
