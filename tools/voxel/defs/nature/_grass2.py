"""Reeds (3 shapes), ferns, grass tufts, tall grass clumps, cattail and sedge clusters. F tier (0.25 stud voxels)."""
from __future__ import annotations

import math

import numpy as np

from _flowers import col, rect


def blade_path(g, x, z, h, dx, dz, lean, role="leaf", tip="leaf.light", width=1):
    """A grass blade: rises h voxels, then its last `lean` steps curve out along (dx, dz), one cell every 2 voxels."""
    top = h
    for y in range(h):
        r = "leaf.shade" if y < 1 else role
        g.set(x, y, z, r)
        if width == 2:
            g.set(x + (1 if dz else 0), y, z + (1 if dx else 0), r)
    for i in range(1, lean + 1):
        yy = h - 1 + (i // 2)
        xx, zz = x + dx * i, z + dz * i
        g.set(xx, yy, zz, tip if i == lean else role)
        if width == 2:
            g.set(xx + (1 if dz else 0), yy, zz + (1 if dx else 0), tip if i == lean else role)


def reeds_v(g, variant):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    if variant == "A":     # cattails: a few tall stalks with brown heads
        stalks = [(0, 0, 15, True), (-3, 2, 12, True), (3, -2, 13, False), (2, 3, 9, False), (-2, -3, 10, True), (-4, -1, 7, False)]
        for dx, dz, h, head in stalks:
            x, z = cx + dx, cz + dz
            col(g, x, 0, h, z, "leaf")
            g.set(x, 0, z, "leaf.shade")
            if head:
                col(g, x, h - 4, h, z, "bark")
                g.set(x, h, z, "bark.dark")
                g.set(x, h + 1, z, "bark.dark")
                g.set(x, h + 2, z, "leaf.light")
            else:
                g.set(x, h, z, "leaf.light")
        for dx, dz in ((4, 1), (-5, 0), (1, 5), (-1, -5)):
            blade_path(g, cx + dx, cz + dz, 4, 1 if dx > 0 else -1 if dx < 0 else 0, 1 if dz > 0 and not dx else 0, 2)
    elif variant == "B":   # papyrus: tall bare stalks topped with umbrella starbursts
        for dx, dz, h in ((0, 0, 20), (-4, 2, 15), (4, -2, 17), (1, 4, 12)):
            x, z = cx + dx, cz + dz
            col(g, x, 0, h, z, "leaf")
            g.set(x, 0, z, "leaf.shade")
            col(g, x, h - 5, h, z, "leaf.light") if False else None
            for ddx, ddz in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                g.set(x + ddx, h, z + ddz, "leaf")
                g.set(x + ddx * 2, h - 1 + (0 if (ddx and ddz) else 0), z + ddz * 2, "leaf.light")
            g.set(x, h + 1, z, "leaf.light")
    else:                  # sedge: a low arching fountain of blades with pale seed plumes
        for ang in range(0, 360, 45):
            a = math.radians(ang)
            dx, dz = round(math.sin(a)), round(-math.cos(a))
            h = 6 + (ang // 45) % 3 * 2
            blade_path(g, cx + dx * 1, cz + dz * 1, h, dx, dz, 3 + (ang // 45) % 2)
        for dx, dz, h in ((0, 0, 14), (-2, 1, 12), (2, -1, 11)):
            col(g, cx + dx, 0, h, cz + dz, "leaf")
            for yy in range(h, h + 3):
                g.set(cx + dx, yy, cz + dz, "leaf_alt" if yy < h + 2 else "leaf_alt.light")


FRONDS8 = [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)]


def frond(g, cx, cz, dx, dz, length, peak, width, start=1, role="leaf", tip="leaf.light"):
    """An arching frond: a spine rising to `peak` then drooping, vertical runs filled so it stays connected, with
    two-voxel-thick leaflet blades each side (fullest in the middle)."""
    prev = start
    for i in range(1, length + 1):
        t = i / length
        y = int(round(start + peak * math.sin(math.pi * min(1.0, t * 0.92))))
        x, z = cx + dx * i, cz + dz * i
        for yy in range(min(prev, y), max(prev, y) + 1):
            g.set(x, yy, z, "leaf.shade" if yy < y else (tip if i == length else role))
        w = int(round(width * math.sin(math.pi * min(1.0, t * 0.85 + 0.15))))
        for s in range(1, w + 1):
            for sgn in (1, -1):
                lx, lz = x - dz * s * sgn, z + dx * s * sgn
                yl = y - (s - 1) // 2
                g.set(lx, yl, lz, tip if (s == w and t > 0.55) else role)
                g.set(lx, yl - 1, lz, "leaf.shade")
        prev = y


def fern_v(g, variant):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    CARD = [(0, -1), (1, 0), (0, 1), (-1, 0)]
    DIAG = [(1, -1), (1, 1), (-1, 1), (-1, -1)]
    if variant == "A":     # four long arching fronds and four short low ones between them
        for dx, dz in CARD:
            frond(g, cx, cz, dx, dz, 9, 7, 2, start=2)
        for dx, dz in DIAG:
            frond(g, cx, cz, dx, dz, 5, 4, 1, start=2)
        g.box(cx - 1, 0, cz - 1, cx + 1, 4, cz + 1, "leaf.shade")
    elif variant == "B":   # vase: steep fronds from a thick crown, leaflets narrow
        for dx, dz in DIAG:
            frond(g, cx, cz, dx, dz, 6, 11, 2, start=3)
        for dx, dz in CARD:
            frond(g, cx, cz, dx, dz, 5, 7, 1, start=3)
        g.box(cx - 1, 0, cz - 1, cx + 1, 6, cz + 1, "leaf.shade")
    else:                  # low spreading fronds plus two curled fiddleheads
        for dx, dz in CARD:
            frond(g, cx, cz, dx, dz, 9, 4, 2, start=1)
        for dx, dz in DIAG:
            frond(g, cx, cz, dx, dz, 6, 3, 2, start=1)
        for fx, fz in ((cx - 1, cz - 1), (cx + 1, cz + 1)):
            for i, (ox, oy) in enumerate(((0, 2), (0, 3), (0, 4), (0, 5), (1, 6), (2, 6), (2, 5), (1, 5))):
                g.set(fx + ox * (1 if fx < cx else -1), oy, fz, "leaf.light" if i > 3 else "leaf")
        g.box(cx - 1, 0, cz - 1, cx + 1, 3, cz + 1, "leaf.shade")


def tuft_v(g, variant):
    """Bigger tufts, 4 x 4 studs: blades 1 voxel wide with leaning tips; A upright fan, B arching spray, C with seed heads."""
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    rng = np.random.default_rng(g.seed + 3)
    if variant == "A":
        spec = [(0, 0, 13, 0, 0), (-2, 1, 11, -1, 0), (2, -1, 11, 1, 0), (0, -2, 9, 0, -1), (-3, -1, 8, -1, 0), (3, 1, 8, 1, 0),
                (1, 3, 9, 0, 1), (-1, 3, 7, 0, 1), (4, -2, 6, 1, 0), (-4, 2, 6, -1, 0)]
        for dx, dz, h, lx, lz in spec:
            blade_path(g, cx + dx, cz + dz, h - 3, lx or 0, lz or 0, 3 if (lx or lz) else 0) if (lx or lz) else col(g, cx + dx, 0, h, cz + dz, "leaf")
            if not (lx or lz):
                g.set(cx + dx, h - 1, cz + dz, "leaf.light")
    elif variant == "B":
        for ang in range(0, 360, 40):
            a = math.radians(ang)
            dx, dz = round(math.sin(a)), round(-math.cos(a))
            base_h = 5 + (ang // 40) % 3 * 2
            blade_path(g, cx + dx, cz + dz, base_h, dx, dz, 4 + (ang // 40) % 3)
        col(g, cx, 0, 12, cz, "leaf")
        g.set(cx, 11, cz, "leaf.light")
    else:
        for dx, dz, h in ((0, 0, 12), (-2, 1, 10), (2, -1, 10), (1, 3, 8), (-3, -2, 8), (3, 2, 7)):
            col(g, cx + dx, 0, h, cz + dz, "leaf")
            g.set(cx + dx, 0, cz + dz, "leaf.shade")
            g.set(cx + dx, h - 1, cz + dz, "leaf.light")
        for dx, dz, h in ((-1, -2, 13), (2, 2, 11), (-3, 1, 9)):    # slim seed spikes
            col(g, cx + dx, 0, h, cz + dz, "leaf")
            for yy in range(h, h + 3):
                g.set(cx + dx, yy, cz + dz, "leaf_alt")
            g.set(cx + dx, h + 3, cz + dz, "leaf_alt.light")


def tall_grass(g, variant):
    """Tall grass clump, 5 x 5 studs, up to 7 studs high."""
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    rng = np.random.default_rng(g.seed + 9)
    pts = []
    for ring, (n, r, hmin, hmax) in enumerate(((1, 0, 22, 26), (6, 3, 16, 22), (10, 6, 10, 16), (8, 8, 7, 10))):
        for i in range(n):
            a = 2 * math.pi * (i / max(1, n) + 0.09 * ring)
            pts.append((cx + int(round(math.sin(a) * r)), cz + int(round(-math.cos(a) * r)), int(rng.integers(hmin, hmax + 1)),
                        int(round(math.sin(a))), int(round(-math.cos(a)))))
    for x, z, h, dx, dz in pts:
        if variant == "A":     # arching tips
            blade_path(g, x, z, h - 3, dx, dz, 3 if (dx or dz) else 0) if (dx or dz) else (col(g, x, 0, h, z, "leaf"), g.set(x, h - 1, z, "leaf.light"))
        elif variant == "B":   # wheat-like: upright stems with seed heads
            col(g, x, 0, h, z, "leaf")
            g.set(x, 0, z, "leaf.shade")
            if h >= 12:
                for yy in range(h, h + 4):
                    g.set(x, yy, z, "leaf_alt" if yy < h + 3 else "leaf_alt.light")
                g.set(x + (1 if dx > 0 else -1 if dx < 0 else 0), h + 1, z + (1 if dz > 0 else -1 if dz < 0 else 0), "leaf_alt")
            else:
                g.set(x, h, z, "leaf.light")
        else:                  # broad two-voxel blades, straight and sword-like with a lighter tip
            blade_path(g, x, z, h, dx, dz, 1, width=2)
