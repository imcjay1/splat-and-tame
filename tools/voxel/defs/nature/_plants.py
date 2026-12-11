"""Bushes, flowers, grass, reeds, mushrooms, sunflowers, hedges, vines. Hand-placed, chunky, readable at distance."""
from __future__ import annotations

import math

import numpy as np

from _helpers_nature import fruit_dots, octa, pmask, rbox, shade_foliage

# ---- bushes -----------------------------------------------------------------------------------------------------
# lobes in 16-voxel-wide units: (dx, cy, dz, rx, ry, rz); k scales to the real grid width.
BUSH = {
    "A": [(0, 6, 0, 6.8, 6, 6.4), (-5.2, 4.2, 1.5, 3.8, 4.2, 3.8), (5.0, 4.0, -1, 4, 4, 4)],   # three even lobes
    "B": [(0.5, 7, 0, 5.4, 7, 5.4), (-4.8, 4, -3.5, 3.6, 4, 3.6), (4.8, 4.2, -3, 3.6, 4, 3.6), (-1.5, 4, 5, 4, 3.6, 3.5)],
    "C": [(-3.6, 5, 0, 5, 5, 5.4), (4.2, 4.3, 1.4, 4.6, 4.3, 4.6), (0.5, 3.4, -4.4, 4.4, 3.2, 3.2), (6, 3, -3, 2.6, 2.8, 2.6)],  # kidney
}
BERRY_SPOTS = {  # (angle from front, height in 16 unit voxels)
    "C": [(5, 3), (38, 6), (70, 3), (300, 4), (330, 7), (100, 5), (20, 8), (55, 9), (350, 4), (210, 4), (250, 6)],
}
FLOWER_SPOTS = {  # (x, z) in 16 unit voxels, flowers sit on the top surface there
    "S": [(5, 7), (10, 6), (8, 10)], "M": [(5, 7), (10, 6), (8, 10), (7, 4)], "L": [(5, 7), (10, 6), (8, 10), (7, 4)]}


def plus_flower(g, x, y, z, petal, centre):
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        g.set(x + dx, y, z + dz, petal)
    g.set(x, y, z, centre)
    g.set(x, y + 1, z, centre)


def top_y(g, x, z):
    ys = np.where(g.solid[x, :, z])[0]
    return int(ys.max()) if len(ys) else None


def bush(g, variant, kind):
    """kind: plain (A), flower (B), berry (C) as chosen by the def; the shape comes from the variant letter."""
    W, H, D = g.shape
    k = W / 16.0
    cx, cz = W / 2, D / 2
    m = np.zeros(g.shape, bool)
    for dx, cy, dz, rx, ry, rz in BUSH[variant]:
        m |= pmask(g, cx + dx * k, cy * k, cz + dz * k, rx * k, ry * k, rz * k, p=2.7, q=2 if W >= 16 else 1, qy=2 if W >= 24 else 1)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=2.5 + k, seed=5, under=1 + (k > 1.5))
    if kind == "berry":
        fruit_dots(g, m, (cx, cz), "roof", [(a, int(round(y * k))) for a, y in BERRY_SPOTS["C"]], size=2)
    if kind == "flower":
        lobes = BUSH[variant]
        pts = [(cx + dx * k, cz + dz * k) for dx, _, dz, *_ in lobes]
        pts += [(cx + dx * k + 2.4 * k, cz + dz * k - 1.8 * k) for dx, _, dz, *_ in lobes[:2 if k <= 1 else 4]]
        if k <= 1:
            pts = pts[:4]
        for i, (px, pz) in enumerate(pts):
            x, z = int(px), int(pz)
            ty = top_y(g, x, z)
            if ty is not None and ty + 2 < H:
                plus_flower(g, x, ty + 1, z, "flower_b" if i % 2 == 0 else "trim", "flower_a" if i % 3 else "leaf_alt")
    return m
