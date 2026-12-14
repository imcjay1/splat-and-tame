"""Rock seal (pass 7, holes7): a dressed rock face for an open side of a rock or massif piece, W wide (X) by H high by
2 deep (Z), in the island's cliff palette (shared atlas, the same GRADE bands as the exterior cliffs).

Massif quarters (T_Rock_MassifTop_64) leave their sides to the rock walls, basalt cliffs leave their backs to the
ground behind them, canyon walls and cave mouths leave their ends to the next piece; where none comes, the side reads
as a hole into the piece. compose/seal.py stacks these against such sides, face out (-Z), back (+Z) on the side plane:
a T course at the top (turf lip, soil, stone, then the light cliff band) and L courses under it (the deeper bands).
The T course's front layer carries broken strata ledges (runs 6 to 16 voxels, 5 to 9 rows apart, one voxel proud),
so it reads as the cliffs round it, not as a slab; L courses are flat, banded faces (few triangles). 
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
    g.box(0, 0, 1, W, H, 2, "rock")
    # broken strata ledges on the front layer of the top course only (the L courses under it are mostly buried in the
    # ground below or seen from afar; bands alone carry them): bands 4 to 7 rows apart, runs of short ledges
    if v["m"] == "T":
        y = H - 2
        while y > 1:
            t = int(rng.integers(1, 3))
            x = int(rng.integers(0, 4))
            while x < W:
                n = int(rng.integers(6, 17))
                if rng.random() < 0.45:
                    g.box(x, max(0, y - t), 0, min(W, x + n), y, 1, "rock")
                x += n + int(rng.integers(3, 8))
            y -= t + int(rng.integers(5, 9))
    else:
        g.box(0, 0, 0, W, H, 1, "rock")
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
