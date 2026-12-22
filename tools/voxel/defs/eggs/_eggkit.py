"""Shared forms for the pods (E_Pod_*), their podiums (E_Podium_*) and nothing else.

One egg = one 40 x 44 x 40 grid at 0.25 studs, centre column (20, 20), base at y = 0. Every part of the egg (its KitId
suffix: Low, Up, and its own moving pieces) is cut out of that same grid, so every part's pivot is the egg's base centre
and the pieces sit right together at one CFrame. Joints (where a part turns) live in src/Client/World/Eggs/EggSpec.luau.

A def gives `paint(E, g, part)` a fresh grid per part; `E.body(...)` returns the egg mask and the two shells.
"""
import math

import numpy as np

W, HH, D = 40, 48, 40
C = 20.0


def meta(parts, budget=1500, size=None, **kw):
    """META for an egg def: one variant per part, all in the shared grid."""
    m = {
        "tier": "F", "size": size or (W, HH, D), "category": "eggs", "palettes": ["pods"], "collision": "none",
        "tags": ["egg", "floating", "exempt-span"], "budget": budget, "texture": "shared",  # never a texture of its own: 80 pieces, one atlas
        "variants": {p: {"part": p} for p in parts},
    }
    m.update(kw)
    return m


class Egg:
    """The body: radius R and height H in voxels, widest at `belly` of its height; `tip` > 0.5 makes a pointier top."""

    def __init__(self, g, R=8.0, H=20, belly=0.40, tip=0.58, seam=None, teeth=6, bite=2, wall=2.0, flat=0.84, cut=0.0, cx=C, cz=C, course=1):
        self.g, self.R, self.H = g, R, H
        X, Y, Z = g.X + 0.5 - cx, g.Y, g.Z + 0.5 - cz
        self.x, self.z = X, Z
        self.y = Y
        self.r = np.sqrt(X * X + Z * Z)
        self.a = np.arctan2(X, -Z)  # 0 at the front (-Z), positive to the right (+X)
        yy = ((Y // course) * course + course / 2) / H  # course 2: two-row bricks, chunkier and half the triangles
        lower = np.sqrt(np.clip(1 - ((belly - yy) / belly) ** 2 * flat, 0, 1))
        u = np.clip((yy - belly) / (1 - belly), 0, 1)
        upper = np.clip(1 - u * u, 0, 1) ** tip
        prof = np.where(yy < belly, lower, upper) * R
        prof = np.round(prof * 2) / 2
        prof = np.where((Y < 0) | (Y >= H), 0, prof)
        self.prof = prof
        rr = self.r
        if cut:  # facets: blend the round section towards an octagon
            ax, az = np.abs(X), np.abs(Z)
            octo = np.maximum(np.maximum(ax, az), (ax + az) * 0.7071)
            rr = self.r * (1 - cut) + octo * 1.04 * cut
        self.rr = rr
        self.mask = (rr <= prof + 0.18) & (prof > 0.4)
        # the hollow: a few stacked square boxes. Seen only through the crack and in the hatch, so it must be cheap
        # (a round one cost a third of every egg's triangles), and never closer to the skin than `wall`
        core = np.zeros(g.shape, bool)
        col = prof[0, :, 0]
        step = 5
        for y0 in range(2, H - 2, step):
            y1 = min(H - 2, y0 + step)
            half = int((min(col[y0], col[y1 - 1]) - wall) * (0.78 if wall >= 2 else 0.95))
            if half >= 2:
                core |= (np.abs(X) < half) & (np.abs(Z) < half) & (Y >= y0) & (Y < y1) & (rr <= prof - wall)
        self.hollow = core
        self.seam = int(round(H * 0.5)) if seam is None else seam
        ang = (self.a / (2 * math.pi) * teeth) % 1.0
        saw = np.abs(ang * 2 - 1)  # 1 at a tooth's tip, 0 in the notch
        self.edge = self.seam + (np.round(saw * bite) if bite else 0)
        self.up = Y >= self.edge
        self.shell = self.mask & ~self.hollow
        self.surface = self.mask & (rr > prof - 1.2)

    def cut(self, part):
        """The shell of one half, painted `trim` outside and dark inside. Returns its mask (empty for other parts)."""
        g = self.g
        if part not in ("Low", "Up"):
            return np.zeros(g.shape, bool)
        half = self.up if part == "Up" else ~self.up
        m = self.shell & half
        g.fill(m, "trim")
        return m

    def lit(self, m, base, light=None, shade=None, hi=0.66, lo=0.24):
        """Base tone with a lit crown and a shaded foot, by height, so the quads stay large."""
        g = self.g
        g.paint(m, base)
        yy = (self.y + 0.5) / self.H
        if light:
            g.paint(m & (yy > hi), light)
        if shade:
            g.paint(m & (yy < lo), shade)

    def inside(self, part, role="ink.light"):
        """Paint what shows only when the egg is open: the inner skin."""
        g = self.g
        near = np.zeros(g.shape, bool)  # shell cells that touch the hollow
        h = self.hollow
        for ax in range(3):
            near |= np.roll(h, 1, ax) | np.roll(h, -1, ax)
        g.paint(self.shell & near & g.solid & (self.rr <= self.prof - 1.2), role)

    def sector(self, n, phase=0.0):
        return np.floor(((self.a / (2 * math.pi)) + phase) * n).astype(int) % n

    def spot(self, ang, y, r):
        """Mask of a round spot on the shell: ang in degrees (0 front, 90 right), y in voxels, r in voxels."""
        a = math.radians(ang)
        i = min(self.H - 1, max(0, int(y)))
        pr = float(self.prof[0, i, 0])
        px, pz = math.sin(a) * pr, -math.cos(a) * pr
        return (self.x - px) ** 2 + (self.y + 0.5 - y) ** 2 + (self.z - pz) ** 2 <= r * r


def disc(g, cx, cz, r, y0, y1, role, cut=0.35):
    m = ((g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2 <= (r + cut * 0.5) ** 2) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def ring(g, cx, cz, r0, r1, y0, y1, role):
    d2 = (g.X + 0.5 - cx) ** 2 + (g.Z + 0.5 - cz) ** 2
    m = (d2 <= (r1 + 0.18) ** 2) & (d2 > (r0 + 0.18) ** 2) & (g.Y >= y0) & (g.Y < y1)
    g.fill(m, role)
    return m


def ball(g, cx, cy, cz, r, role, light=None, shade=None, sy=1.0):
    d2 = ((g.X + 0.5 - cx) / r) ** 2 + ((g.Y + 0.5 - cy) / (r * sy)) ** 2 + ((g.Z + 0.5 - cz) / r) ** 2
    m = d2 <= 1.0
    g.fill(m, role)
    if light:
        g.paint(m & (g.Y + 0.5 > cy + r * sy * 0.35), light)
    if shade:
        g.paint(m & (g.Y + 0.5 < cy - r * sy * 0.45), shade)
    return m


def crystal(g, cx, cy, cz, h, w, role="ice", lean=(0.0, 0.0), tip=None, light=None, shade=None):
    """A chunky crystal: square prism of half width w, tapering over its top third, leaning by (dx, dz) per voxel up.
    Its left face is lit and its right shaded, so it reads as cut even in one flat colour."""
    t = g.Y + 0.5 - cy
    x, z = g.X + 0.5 - (cx + lean[0] * t), g.Z + 0.5 - (cz + lean[1] * t)
    body = np.clip((h - t) / max(1.0, h * 0.42), 0, 1) * w
    body = np.maximum(np.round(body * 2) / 2, 0.5)
    m = (t >= 0) & (t < h) & (np.abs(x) <= body) & (np.abs(z) <= body)
    g.fill(m, role)
    if light:
        g.paint(m & (x < -0.01) & (z < body * 0.4), light)
    if shade:
        g.paint(m & (x > 0.6), shade)
    if tip:
        g.paint(m & (t > h * 0.72), tip)
    return m


def drips(E, m, base, role, length=(2, 6), n=12, seed=0, light=None):
    """Icing or paint running down from height `base`: n tongues of whole-voxel width with rounded, uneven ends."""
    rng = np.random.default_rng(seed)
    lens = rng.integers(length[0], length[1] + 1, n)
    s = E.sector(n)
    ln = np.take(lens, s)
    f = ((E.a / (2 * math.pi)) * n) % 1.0
    ln = ln - np.where((f < 0.18) | (f > 0.82), 2, 0)
    d = m & (E.y >= base - ln) & E.surface
    E.g.paint(d, role)
    if light:
        E.g.paint(d & (E.y >= base - 1) & (E.y < base), light)
    return d
