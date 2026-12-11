"""Shared helpers for the nature kit (trees, rocks, bushes, flowers ...). Generic, so other modellers may use them.

Design rules these helpers encode (from the critique of the proof batch):
- silhouettes are built from a few deliberate, chunky pieces (tiers, lobes, slabs), never from one noisy blob;
- tone comes from the lighting logic (lit tops, shaded undersides) plus a few big clumps, not salt-and-pepper;
- accents (fruit, spots, flowers) are placed by hand at a size that reads at 30 to 80 studs (2 x 2 voxel minimum).
All coordinates are voxel indices; centres are in voxel units (cell centres at +0.5).
"""
from __future__ import annotations

import math

import numpy as np

from voxkit import noise

# Roles. Meadow has no pink blossom role yet, so blossom is derived from roof.light (peach in meadow, pink in candy).
# Change these three lines when the palette agent adds a real `blossom` role.
BLOSSOM, BLOSSOM_LIGHT, BLOSSOM_SHADE = "roof.light", "roof.light.light", "roof"


# ---- shapes ---------------------------------------------------------------------------------------------------
def pmask(g, cx, cy, cz, rx, ry, rz, p=2.6, q=1, qy=None):
    """Superellipsoid mask: p = 2 is an ellipsoid, larger is boxier. 2.4 to 3 gives the pack's chunky rounded look.
    q snaps the shape to q x q x qy voxel blocks (q=2 gives steps of one stud at 0.5 voxels: fewer, bolder steps)."""
    qy = q if qy is None else qy
    X = (g.X // q) * q + q / 2.0
    Y = (g.Y // qy) * qy + qy / 2.0
    Z = (g.Z // q) * q + q / 2.0
    d = np.abs((X - cx) / rx) ** p + np.abs((Y - cy) / ry) ** p + np.abs((Z - cz) / rz) ** p
    return d <= 1.0


def rbox(g, x0, y0, z0, x1, y1, z1, role, corner=1, top=0, bottom=0):
    return g.chamfer_box(x0, y0, z0, x1, y1, z1, role, corner=corner, top=top, bottom=bottom)


def octa(g, cx, cz, y0, y1, r, role, cut=None, rz=None):
    """Octagonal prism: a square of half-width r (rz for depth) with its corners cut by `cut` voxels."""
    rz = r if rz is None else rz
    cut = max(1, int(round(min(r, rz) * 0.45))) if cut is None else cut
    dx, dz = np.abs(g.X + 0.5 - cx), np.abs(g.Z + 0.5 - cz)
    m = (dx <= r) & (dz <= rz) & (dx + dz <= r + rz - cut) & (g.Y >= y0) & (g.Y < y1)
    if role is not None:
        g.fill(m, role)
    return m


def tier_stack(g, cx, cz, y0, tiers, role):
    """Stack of octagonal slabs, bottom first: tiers = [(height, half_width, dx, dz), ...]; dx/dz offset the slab so the
    stack leans a little, like a hand-placed pixel tree. Returns the union mask."""
    m = np.zeros(g.shape, bool)
    y = y0
    for h, r, dx, dz in tiers:
        m |= octa(g, cx + dx, cz + dz, y, y + h, r, None)
        y += h
    g.fill(m, role)
    return m


def disc_row(g, mask, cx, cz, y, r, role):
    m = octa(g, cx, cz, y, y + 1, r, None)
    g.fill(m, role)
    mask |= m


# ---- painting -------------------------------------------------------------------------------------------------
def shade_foliage(g, mask, base="leaf", light="leaf.light", shade="leaf.shade", clump=4.0, seed=0, top_mix=0.35,
                  under=2):
    """Lighting logic for a leafy mass: lit tops (with a mosaic of base tone on wide plateaus), shaded undersides
    (`under` voxel layers), and a few big tone clumps on the sides. No per-voxel speckle."""
    g.fill(mask, base)
    n = noise.value3d(g.shape, clump, g.seed + 61 + seed, octaves=1)
    sidemask = mask & ~g.exposed_top()
    g.paint(sidemask & (n > 0.70), light)
    g.paint(sidemask & (n < 0.24), shade)
    top = g.exposed_top() & mask
    n2 = noise.value2d(g.W, g.D, clump * 0.8, g.seed + 83 + seed)[:, None, :]
    g.paint(top, light)
    g.paint(top & (n2 < top_mix), base)
    # undersides: a cell with empty (or ground-level) space below it, plus the layer above
    below = np.zeros(g.shape, bool)
    below[:, 1:, :] = ~g.solid[:, :-1, :]
    below[:, 0, :] = False
    ud = mask & below
    cur = ud
    for _ in range(max(0, under - 1)):
        nxt = np.zeros(g.shape, bool)
        nxt[:, 1:, :] = cur[:, :-1, :]
        cur = nxt & mask
        ud = ud | cur
    g.paint(ud, shade)


def trunk(g, cx, cz, y0, y1, hw, role="bark", shade="bark.shade", flare=2, flare_h=2, streak=3, seed=0, hz=None):
    """Short, thick trunk with a stepped root flare and vertical bark streaks. hw = half-width in voxels."""
    hz = hw if hz is None else hz
    m = octa(g, cx, cz, y0, y1, hw, role, cut=1 if hw >= 2 else 0, rz=hz)
    if flare:
        for i in range(flare_h):
            f = flare - i if flare - i > 0 else 0
            if f:
                m |= octa(g, cx, cz, y0, y0 + flare_h - i, hw + f, role, cut=max(1, hw // 2 + 1), rz=hz + f)
    # streaks: columns of shade on every `streak`-th x column, broken so they read as bark, not stripes
    col = (g.X + (g.Z // 2)) % streak == 0
    r = noise.hash3(g.X, g.Y // 3, g.Z, g.seed + 7 + seed)
    g.paint(m & col & (r < 0.75), shade)
    g.paint(m & g.exposed_side() & (r > 0.93), shade)
    return m


def fruit_dots(g, mask, centre, role, spots, size=2, protrude=1):
    """Place `size` x `size` fruit blobs on the outside of mask. spots = [(angle_degrees, y), ...] measured from
    `centre` (cx, cz); angle 0 faces -Z (front), 90 faces +X. Each sits half in, half out of the surface."""
    cx, cz = centre
    for ang, y in spots:
        a = math.radians(ang)
        dx, dz = math.sin(a), -math.cos(a)
        r = 0.0
        last = None
        while r < max(g.W, g.D):
            x, z = int(cx + dx * r), int(cz + dz * r)
            if 0 <= x < g.W and 0 <= z < g.D and 0 <= y < g.H and mask[x, y, z]:
                last = (x, z)
            elif last is not None:
                break
            r += 0.5
        if last is None:
            continue
        x, z = last
        if abs(dx) >= abs(dz):
            sg = 1 if dx > 0 else -1
            for t in range(size):
                for u in range(size):
                    for k in range(-1, protrude):
                        g.set(x + sg * (k + 1) - (0 if sg > 0 else 0), y + u, z + t, role)
        else:
            sg = 1 if dz > 0 else -1
            for t in range(size):
                for u in range(size):
                    for k in range(-1, protrude):
                        g.set(x + t, y + u, z + sg * (k + 1), role)


def moss_cap(g, mask, role="grass", light="grass.light", depth=1, seed=0, scale=3.0, threshold=0.45, drip=1):
    """A mossy top: patches of `role` on the sky-facing cells of mask, with drips down the sides."""
    top = g.exposed_top() & mask
    n = noise.value2d(g.W, g.D, scale, g.seed + 301 + seed, octaves=2)[:, None, :]
    cap = top & (n > threshold)
    cur = cap
    for _ in range(depth - 1):
        nxt = np.zeros(g.shape, bool)
        nxt[:, :-1, :] = cur[:, 1:, :]
        cur = nxt & mask
        cap = cap | cur
    g.paint(cap, role)
    if drip:
        side = g.exposed_side() & mask
        d = np.zeros(g.shape, bool)
        d[:, :-1, :] = cap[:, 1:, :]
        j = noise.hash3(g.X, g.Y, g.Z, g.seed + 311 + seed)
        g.paint(d & side & (j < 0.5), role)
    g.paint(cap & (noise.hash3(g.X, g.Y, g.Z, g.seed + 313 + seed) < 0.22), light)
    return cap


def crack(g, mask, x, z, y0, y1, role, face="-z"):
    """A 1-voxel crack line down a face (rock detail that reads at distance)."""
    for y in range(y0, y1):
        for k in range(0, g.D if face in ("-z",) else g.W):
            xx, zz = (x, k) if face in ("-z", "+z") else (k, z)
            if face == "+z":
                zz = g.D - 1 - k
            if 0 <= xx < g.W and 0 <= zz < g.D and 0 <= y < g.H and mask[xx, y, zz]:
                g.data[xx, y, zz] = g.role(role)
                break


def seg(g, p0, p1, w, role, taper=0):
    """A w x w square-section bar of voxels from p0 to p1 (x, y, z voxel coordinates): limbs, leaning trunks, canes.
    taper reduces the width by that many voxels at p1."""
    p0, p1 = np.array(p0, float), np.array(p1, float)
    n = int(max(abs(p1 - p0)) + 1)
    for i in range(n + 1):
        t = i / max(1, n)
        x, y, z = np.round(p0 + (p1 - p0) * t).astype(int)
        ww = max(1, int(round(w - taper * t)))
        g.box(x - ww // 2, y, z - ww // 2, x - ww // 2 + ww, y + 1, z - ww // 2 + ww, role)


def ball(g, cx, cy, cz, r, role):
    m = (g.X + 0.5 - cx) ** 2 + (g.Y + 0.5 - cy) ** 2 + (g.Z + 0.5 - cz) ** 2 <= r * r
    if role is not None:
        g.fill(m, role)
    return m
