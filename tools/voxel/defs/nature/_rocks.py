"""Rocks and boulders built from a few hand-listed chamfered slabs (a leaning stack, twin stones, a shard), lit like
stone: pale sunlit top planes, a dark base band, a crack and optional moss. No noise blobs."""
from __future__ import annotations

import numpy as np

from _helpers_nature import moss_cap, rbox
from voxkit import noise

# slabs in 16 wide units: (x0, x1, y0, y1, z0, z1, corner)
ROCK = {
    "A": dict(slabs=[(0, 15, 0, 5, 2, 15, 2), (3, 16, 5, 9, 3, 13, 2), (7, 14, 9, 12.5, 5, 11, 1)], pebbles=[(0, 3, 0, 3.4, 1), (12.5, 3, 12, 3.2, 1)], moss=True, crack=(0.55, 3, 9)),
    "B": dict(slabs=[(0, 10.5, 0, 9, 3, 15, 2), (1, 8, 9, 12, 4.5, 12, 1), (8, 15, 0, 5, 0.5, 9, 2), (9.5, 14, 5, 7, 2, 7.5, 1)], pebbles=[(11, 3, 11.5, 3.4, 1)], moss=False, crack=(0.28, 2, 8)),
    "C": dict(slabs=[(1, 14, 0, 4, 3, 14, 2), (1, 10, 4, 9, 4, 13, 2), (2, 8, 9, 12.5, 5, 11, 1), (10, 15, 0, 3, 1, 7, 1)], pebbles=[(11, 3, 11, 3.2, 1)], moss=True, crack=(0.3, 4, 11)),
}


def rock(g, variant, k=None):
    W, H, D = g.shape
    k = (W / 16.0) if k is None else k
    hk = H / 12.0
    spec = ROCK[variant]
    m = np.zeros(g.shape, bool)
    for x0, x1, y0, y1, z0, z1, c in spec["slabs"]:
        m |= rbox(g, int(round(x0 * k)), int(round(y0 * hk)), int(round(z0 * k)), int(round(x1 * k)), int(round(y1 * hk)),
                  int(round(z1 * k)), "rock", corner=max(1, int(round(c * k / 1.4))))
    for px, ph, pz, pw, pc in spec["pebbles"]:  # small satellite stones sitting on the ground
        x0, z0 = int(round(px * k)), int(round(pz * k))
        w = max(2, int(round(pw * k)))
        m |= rbox(g, x0, 0, z0, min(W, x0 + w), max(1, int(round(ph * hk * 0.45))), min(D, z0 + w), "rock", corner=1)
    # lighting: sunlit top planes, dark base band, a few chips
    n = noise.value3d(g.shape, 3.0 * max(1, k), g.seed + 9)
    g.paint(m & (n < 0.3), "rock.shade")
    g.paint(m & (g.Y < max(1, round(H * 0.16))), "rock.shade")
    top = g.exposed_top() & m
    g.paint(top, "stone")
    g.paint(top & (n > 0.62), "stone.light")
    if spec["moss"]:
        moss_cap(g, m, "grass", "grass.light", depth=1, seed=4, scale=2.5 * max(1, k), threshold=0.6, drip=1)
    # crack: a 1 voxel line down the front face of the stack, with one branch
    cx, y0, y1 = int(round(spec["crack"][0] * W)), int(round(spec["crack"][1] * hk)), int(round(spec["crack"][2] * hk))
    x = cx
    for y in range(y1 - 1, y0 - 1, -1):
        zs = np.where(m[x, y, :])[0]
        if len(zs):
            g.set(x, y, int(zs.min()), "rock.shade")
            if (y - y0) % 3 == 2:
                x = max(1, min(W - 2, x + (1 if (y + cx) % 2 else -1)))
    return m
