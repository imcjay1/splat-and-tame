"""Deterministic value noise on integer voxel grids (numpy, vectorised).

All functions take a seed so the same builder always produces the same asset. `period` makes the noise wrap, so
tiles that sit side by side get patches that continue across the seam.
"""
from __future__ import annotations

import numpy as np


def _hash(ix, iy, iz, seed):
    # integer hash -> [0,1); cheap and stable across machines (no platform RNG involved)
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + iz.astype(np.int64) * 2147483647
         + np.int64(seed) * 144665) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF).astype(np.float64) / float(0x1000000)


def hash3(x, y, z, seed: int = 0):
    """Per-voxel random value in [0,1) for integer coordinate arrays."""
    return _hash(np.asarray(x), np.asarray(y), np.asarray(z), seed)


def _smooth(t):
    return t * t * (3 - 2 * t)


def value2d(w: int, d: int, scale: float, seed: int = 0, octaves: int = 1, period: int | None = None,
            offset=(0, 0)):
    """2D value noise in [0,1], shape (w, d). scale is the feature size in voxels."""
    xs = (np.arange(w) + offset[0])[:, None].astype(np.float64)
    zs = (np.arange(d) + offset[1])[None, :].astype(np.float64)
    total = np.zeros((w, d))
    amp, norm, sc = 1.0, 0.0, float(scale)
    for o in range(octaves):
        fx, fz = xs / sc, zs / sc
        x0, z0 = np.floor(fx), np.floor(fz)
        tx, tz = _smooth(fx - x0), _smooth(fz - z0)
        x0 = x0.astype(np.int64)
        z0 = z0.astype(np.int64)
        cells = None
        if period:
            cells = max(1, int(round(period / sc)))

        def h(ix, iz):
            if cells:
                ix, iz = ix % cells, iz % cells
            return _hash(ix + 0 * iz, iz + 0 * ix, np.zeros_like(ix + iz), seed + o * 1013)

        v00, v10 = h(x0, z0), h(x0 + 1, z0)
        v01, v11 = h(x0, z0 + 1), h(x0 + 1, z0 + 1)
        a = v00 + (v10 - v00) * tx
        b = v01 + (v11 - v01) * tx
        total += amp * (a + (b - a) * tz)
        norm += amp
        amp *= 0.5
        sc /= 2.0
    return total / norm


def value3d(shape, scale: float, seed: int = 0, octaves: int = 1):
    """3D value noise in [0,1] over a (w, h, d) grid."""
    w, hgt, d = shape
    X = np.arange(w)[:, None, None].astype(np.float64)
    Y = np.arange(hgt)[None, :, None].astype(np.float64)
    Z = np.arange(d)[None, None, :].astype(np.float64)
    total = np.zeros(shape)
    amp, norm, sc = 1.0, 0.0, float(scale)
    for o in range(octaves):
        fx, fy, fz = X / sc, Y / sc, Z / sc
        x0, y0, z0 = np.floor(fx), np.floor(fy), np.floor(fz)
        tx, ty, tz = _smooth(fx - x0), _smooth(fy - y0), _smooth(fz - z0)
        x0, y0, z0 = x0.astype(np.int64), y0.astype(np.int64), z0.astype(np.int64)
        s = seed + o * 7919
        c = {}
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    c[dx, dy, dz] = _hash(x0 + dx + 0 * y0 + 0 * z0, y0 + dy + 0 * x0 + 0 * z0, z0 + dz + 0 * x0 + 0 * y0, s)
        x00 = c[0, 0, 0] + (c[1, 0, 0] - c[0, 0, 0]) * tx
        x10 = c[0, 1, 0] + (c[1, 1, 0] - c[0, 1, 0]) * tx
        x01 = c[0, 0, 1] + (c[1, 0, 1] - c[0, 0, 1]) * tx
        x11 = c[0, 1, 1] + (c[1, 1, 1] - c[0, 1, 1]) * tx
        y0v = x00 + (x10 - x00) * ty
        y1v = x01 + (x11 - x01) * ty
        total += amp * (y0v + (y1v - y0v) * tz)
        norm += amp
        amp *= 0.5
        sc /= 2.0
    return total / norm
