"""Collision boxes for a kit piece (world_spec 6.1): greedy 3D boxes on a 1-stud lattice, at most 12 per prop.

Art MeshParts never collide (spec 2.4); BuildStages makes invisible Parts from these boxes instead. If a piece needs
more than max_boxes at 1 stud, the lattice coarsens (2, 4 studs) until it fits, which only ever over-covers.
Walkable ground pieces get one flat box from the base to groundY.
"""
from __future__ import annotations

import numpy as np


def _greedy_boxes(occ: np.ndarray) -> list[tuple[int, int, int, int, int, int]]:
    occ = occ.copy()
    X, Y, Z = occ.shape
    boxes = []
    # y outermost so boxes prefer to be wide and flat (cheaper to stand on, fewer seams)
    for y in range(Y):
        for x in range(X):
            for z in range(Z):
                if not occ[x, y, z]:
                    continue
                x1 = x + 1
                while x1 < X and occ[x1, y, z]:
                    x1 += 1
                z1 = z + 1
                while z1 < Z and occ[x:x1, y, z1].all():
                    z1 += 1
                y1 = y + 1
                while y1 < Y and occ[x:x1, y1, z:z1].all():
                    y1 += 1
                occ[x:x1, y:y1, z:z1] = False
                boxes.append((x, y, z, x1, y1, z1))
    return boxes


def boxes(grid, voxel: float, tier: str, walkable_y: int | None = None, max_boxes: int = 12) -> list[dict]:
    W, H, D = grid.shape
    if walkable_y is not None:
        return [{"c": [0.0, walkable_y * voxel / 2, 0.0], "s": [W * voxel, walkable_y * voxel, D * voxel]}]
    solid = grid.solid
    if not solid.any():
        return []
    b = max(1, int(round(1.0 / voxel)))  # voxels per 1-stud cell
    while True:
        nx, ny, nz = -(-W // b), -(-H // b), -(-D // b)
        pad = np.zeros((nx * b, ny * b, nz * b), bool)
        pad[:W, :H, :D] = solid
        # a cell is solid when at least a third of it is filled: thin trims and tufts never block movement
        frac = pad.reshape(nx, b, ny, b, nz, b).mean(axis=(1, 3, 5))
        occ = frac >= (1 / 3 if b > 1 else 0.5)
        bx = _greedy_boxes(occ)
        if len(bx) <= max_boxes or b * voxel >= 8:
            break
        b *= 2
    out = []
    for x0, y0, z0, x1, y1, z1 in bx:
        lo = np.array([x0, y0, z0]) * b
        hi = np.minimum(np.array([x1, y1, z1]) * b, [W, H, D])
        c = ((lo + hi) / 2 - [W / 2, 0, D / 2]) * voxel
        s = (hi - lo) * voxel
        out.append({"c": [round(float(v), 4) for v in c], "s": [round(float(v), 4) for v in s]})
    return out
