"""Rock seal (pass 7, holes7): a dressed rock face for an open side of a rock or massif piece, W wide (X) by H high by
2 deep (Z), in the island's cliff palette (shared atlas, the same GRADE bands as the exterior cliffs).

Massif quarters (T_Rock_MassifTop_64) leave their sides to the rock walls, basalt cliffs leave their backs to the
ground behind them, canyon walls and cave mouths leave their ends to the next piece; where none comes, the side reads
as a hole into the piece. compose/seal.py stacks these against such sides, face out (-Z), back (+Z) on the side plane:
a T course at the top (turf lip, soil, stone, then the light cliff band) and L courses under it (the deeper bands).
Both faces are rough-cut: blocks 8 wide and 3 high in a brick bond, each in the front or the back layer by turns, so no
plane of either face is bigger than a block and it never reads as a slab (flatwall.py).
Variants: W8, W16, W64 by H8, H16, H32, each T or L."""
import os, sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "exterior"))
import _exterior as X  # noqa: E402

WIDTHS = (8, 16, 64)
HEIGHTS = (8, 16, 32)
VARIANTS = {f"W{w}H{h}{m}": {"w": w, "h": h, "m": m} for w in WIDTHS for h in HEIGHTS for m in "TL"}


def _size(params, tile):
    v = VARIANTS[params.get("variant", "W16H16T")]
    return (v["w"], v["h"], 2)


META = {
    "name": "T_Seal_Rock", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "seal"],
    "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": _size, "texture": "shared", "collision": "none",
    "variants": VARIANTS, "budget": 900,
}


def build(g, ctx):
    W, H, D = g.shape
    v = VARIANTS[ctx.params.get("variant", "W16H16T")]
    rng = np.random.default_rng(ctx.seed)
    # rough-cut courses, both faces: blocks 8 wide and 3 high (24 studs2, the flatwall limit; 4 wide doubled the
    # triangles, pass 7 phone cost) in a brick bond, each block in the front layer (z 0) or
    # the back layer (z 1) by turns, the next course offset by one block. Every block covers its own patch, so the piece
    # still closes the whole side, yet no plane of either face is bigger than one block (24 studs2): flatwall.py counts
    # any side face of one material over 24 studs2 and 3 high as a flat wall, and the back shows wherever the sealed
    # piece is open on its far side too (a solid back read as a slab from across the island)
    y, k = H, 0
    while y > 0:
        y0 = max(0, y - 3)
        for j, x in enumerate(range(0, W, 8)):
            z = (j + k) % 2
            g.box(x, y0, z, min(W, x + 8), y, z + 1, "rock")
        y, k = y0, k + 1
    top = H
    if v["m"] == "T":
        # turf lip: the top row, a ragged drip of 0 to 2 rows down the front in runs
        X.paint_shared(g, top, ctx.seed, depth0=0.0, snap=3)
        g.box(0, H - 1, 0, W, H, D, "grass")
        x = 0
        while x < W:
            n = int(rng.integers(4, 10))
            d = int(rng.choice((0, 0, 0, 1, 2)))
            if d:
                m = np.zeros(g.shape, bool)
                m[x:x + n, H - 1 - d:H - 1, :] = True
                g.fill(m & g.solid, "grass")
            x += n
    else:
        X.paint_shared(g, top, ctx.seed, depth0=16.0, snap=3)
