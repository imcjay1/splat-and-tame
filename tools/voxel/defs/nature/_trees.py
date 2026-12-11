"""Tree family generators (puff, blossom, fruit, oak). Thin def files call these.

A tree is: a short thick trunk with a stepped root flare, then a canopy built from a hand-listed set of overlapping
rounded discs and lobes (tiers), lit from above: light tops, dark undersides. Variants A, B and C differ in tier
count, lean, lobe layout, trunk roots and branch stubs, so a grove never looks stamped.
Lobe = (dx, cy, dz, rx, ry, rz) in M-size voxel units; `k` scales to S (0.62) and L (1.54).
"""
from __future__ import annotations

import math
import zlib

import numpy as np

from _helpers_nature import (BLOSSOM, BLOSSOM_LIGHT, BLOSSOM_SHADE, fruit_dots, octa, pmask, shade_foliage, trunk)

# canopy specs in M units (grid 26 wide, centre 13). (dx, cy, dz, rx, ry, rz)
PUFF = {
    "A": dict(  # three even tiers and a cap: the classic puff tower, symmetrical
        lobes=[(0, 12.5, 0, 12.5, 5.5, 12.5), (0, 19, 0, 10, 5, 10), (0, 25.5, 0, 6.8, 4.8, 6.8), (0, 29.5, 0, 3.6, 3.6, 3.6)],
        trunk=dict(hw=3, top=11, flare=1, flare_h=2), roots=[(1, 0), (-1, 0), (0, 1), (0, -1)], stub=None),
    "B": dict(  # lopsided cloud: one big puff, a low right lobe, a back-left lobe and a leaning top; knot and stub
        lobes=[(-1, 18, 0, 10.5, 8.5, 10.5), (7.5, 13.5, -1, 5.8, 5.2, 5.8), (-6.5, 24, 3.5, 5.6, 5, 5.6),
               (1.5, 27.5, -1, 6.5, 5, 6.5), (-4, 12.5, -6, 5, 4.5, 5)],
        trunk=dict(hw=2.5, top=11, flare=1, flare_h=2), roots=[(1, 0)], stub="right"),
    "C": dict(  # wide parasol: a flat low tier with front lobes, a tall inner puff and an off-centre knob
        lobes=[(0, 14, 0, 12.8, 4.6, 12.8), (-9, 15.5, -6, 4.5, 4.6, 4.5), (9, 15.5, -5, 4.5, 4.6, 4.5), (0, 21, 1, 9, 6, 9),
               (2.5, 28, 0, 5.2, 4.6, 5.2)],
        trunk=dict(hw=3.5, top=12, flare=2, flare_h=2), roots=[(1, 0), (-1, 0), (0, -1)], stub="both"),
}
PUFF_H = {"S": 24, "M": 36, "L": 56}
PUFF_W = {"S": 16, "M": 26, "L": 40}
BASE_M = 26.0
LIFT = 3.0  # canopy lift in M units, so the trunk shows


def _canopy_mask(g, spec, k, cx, cz, extra=None, flip=False):
    m = np.zeros(g.shape, bool)
    lobes = list(spec["lobes"]) + list(extra or [])
    for dx, cy, dz, rx, ry, rz in lobes:
        if flip:
            dx = -dx
        m |= pmask(g, cx + dx * k, (cy + LIFT) * k, cz + dz * k, rx * k, ry * k, rz * k, p=2.7, q=2, qy=2 if k >= 0.9 else 1)
    return m


def _stub(g, cx, cz, y, side, hw, w=2, length=3):
    sgn = 1 if side == "right" else -1
    x0 = int(cx + hw) if sgn > 0 else int(cx - hw - length)
    g.box(x0, y, int(cz - w // 2), x0 + length, y + w, int(cz - w // 2) + w, "bark")
    g.box(x0 + (length - 1 if sgn > 0 else 0), y + w, int(cz - w // 2), x0 + (length if sgn > 0 else 1), y + w + 1,
          int(cz - w // 2) + w, "bark")


def puff_tree(g, size, variant, kind="puff", fruit=None, flip=False):
    W, H, D = g.shape
    k = W / BASE_M
    cx, cz = W / 2, D / 2
    spec = PUFF[{"puff": {"A": "A", "B": "B", "C": "C"}, "blossom": {"A": "C", "B": "A", "C": "B"},
                 "fruit": {"A": "B", "B": "C", "C": "A"}}[kind][variant]]
    flip = flip or (kind == "blossom" and variant == "C")
    s = spec["trunk"]
    hw = max(2, round(s["hw"] * k * 0.85))
    top = round(s["top"] * k)
    # trunk first so the canopy sits over it
    tr = trunk(g, cx, cz, 0, top, hw, flare=max(1, round(s["flare"] * k)), flare_h=max(2, round(s["flare_h"] * k)),
               streak=3)
    fr = hw + max(1, round(s["flare"] * k))  # flare radius: root ridges start here and run out along the ground
    rl = max(2, round(3 * k))
    rw = 2 if k < 1.2 else 3
    for rx, rz in spec["roots"]:
        if rx:
            x0 = int(cx + rx * (fr - 1)) if rx > 0 else int(cx - fr + 1 - rl)
            g.box(x0, 0, int(cz - rw // 2), x0 + rl, 1, int(cz - rw // 2) + rw, "bark.shade")
        else:
            z0 = int(cz + rz * (fr - 1)) if rz > 0 else int(cz - fr + 1 - rl)
            g.box(int(cx - rw // 2), 0, z0, int(cx - rw // 2) + rw, 1, z0 + rl, "bark.shade")
    if spec["stub"] in ("right", "both"):
        _stub(g, cx, cz, top - 3, "right", hw, w=2 if k < 1.2 else 3, length=max(2, round(3 * k)))
    if spec["stub"] == "both":
        _stub(g, cx, cz, top - 5, "left", hw, w=2 if k < 1.2 else 3, length=max(2, round(3 * k)))
    # extra scalloping for L so it does not read as a scaled-up M
    extra = None
    if k > 1.2:
        extra = [(dx * 1.0, cy - 2.0 + 1.0 * (i % 2), dz, 3.4, 3.2, 3.4) for i, (dx, cy, dz) in enumerate(
            [(-11, 12, 2), (11, 12.5, 4), (3, 12, 11.5), (-5, 18, -9), (8, 19, -7), (-8, 23, 7), (7, 23.5, 8)])]
    m = _canopy_mask(g, spec, k, cx, cz, extra, flip)
    m &= g.Y >= max(0, top - round(3 * k))
    if kind in ("puff", "fruit"):
        shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.5 + k, seed=zlib.crc32(variant.encode()) % 7)  # stable across runs (str hash is per-process)
    else:
        shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.5 + k, seed=3)
        _blossom_details(g, m, cx, cz, k, variant)
    if fruit:
        role, spots = fruit
        fruit_dots(g, m, (cx, cz), role, [(a, round((y + LIFT) * k)) for a, y in spots], size=3)
    return m


def _blossom_details(g, m, cx, cz, k, variant):
    """Blossom drifts: big clumps of flower_a.light (white-pink in Blossom areas, peach in Spring) over a canopy that
    keeps its LEAF roles, so palettes re-hue it per area. Hanging 3 x 3 x 3 clumps under the lowest tier and a few
    3 x 3 petal pads on top read from every angle."""
    from voxkit import noise
    n3 = noise.value3d(g.shape, 4.5, g.seed + 77, octaves=1)
    g.paint(m & (n3 > 0.56), "flower_a.light")
    g.paint(m & (n3 > 0.74), "flower_a")
    top = g.exposed_top() & m
    g.paint(top & (noise.value2d(g.W, g.D, 5.0, g.seed + 78)[:, None, :] > 0.5), "flower_a.light")
    hang = {"A": [(30, 0), (120, 1), (200, 0), (300, 1)], "B": [(60, 1), (150, 0), (250, 1), (330, 0)],
            "C": [(0, 1), (90, 0), (180, 1), (270, 0)]}[variant]
    for ang, j in hang:
        a = math.radians(ang)
        r = 9.5 * k - j * 2
        x, z = int(cx + math.sin(a) * r) - 1, int(cz - math.cos(a) * r) - 1
        ys = np.where(m[x + 1, :, z + 1])[0]
        if len(ys):
            y0 = int(ys.min())
            for dy, role in ((1, "flower_a.light"), (2, "flower_a"), (3, "flower_a.shade")):
                for dx in range(3):
                    for dz in range(3):
                        if dy == 3 and (dx != 1 or dz != 1):
                            continue
                        g.set(x + dx, y0 - dy, z + dz, role)


# fruit spots: (angle from front, height in M units)
APPLES = [(10, 15), (48, 19), (80, 14), (28, 24), (345, 20), (315, 15), (120, 17), (205, 18), (255, 15), (300, 22)]
PEARS = [(0, 16), (35, 22), (68, 15), (330, 21), (305, 15), (110, 19), (220, 16), (270, 21)]


def oak_xl(g, variant):
    """60 stud milestone oak at 1 stud per voxel (T tier). A: broad crown with a lobe to each side. B: twin crowns on a
    forked trunk. C: stacked tiers with a hollow in the trunk and a big branch stub. Anchor = trunk base centre."""
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    hw = {"A": 5, "B": 5, "C": 6}[variant]
    top = {"A": 22, "B": 17, "C": 24}[variant]
    trunk(g, cx, cz, 0, top, hw, flare=3, flare_h=4, streak=3, hz=hw)
    # root buttresses: long low wedges
    for sx, sz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for i in range(5):
            r = hw + 3 + i
            hgt = max(1, 3 - i // 2)
            x0, z0 = int(cx + sx * r - 1), int(cz + sz * r - 1)
            g.box(x0, 0, z0, x0 + 2 + (1 if sx > 0 else 0), hgt, z0 + 2 + (1 if sz > 0 else 0), "bark")
    m = np.zeros(g.shape, bool)
    if variant == "A":
        lobes = [(0, 40, 0, 22, 12, 22), (-14, 34, 4, 12, 9, 12), (15, 33, -4, 12, 9, 12), (2, 50, 1, 14, 8, 14),
                 (-4, 31, -14, 10, 7, 10), (7, 30, 14, 10, 7, 10)]
        branches = [(-1, 0, 1), (1, 0, 1)]
    elif variant == "B":
        lobes = [(-13, 38, 0, 17, 11, 17), (13, 41, 2, 17, 11, 17), (0, 46, 0, 12, 8, 12), (-18, 28, -6, 8, 6, 8),
                 (18, 31, 6, 8, 6, 8), (0, 33, 0, 10, 6, 10), (-12, 51, 1, 9, 6, 9)]
        branches = [(-1, 0, 2), (1, 0, 2)]
    else:
        lobes = [(0, 33, 0, 21, 8, 21), (0, 42, 0, 17, 8, 17), (0, 50, 0, 12, 7, 12), (1, 56, 0, 6, 4, 6),
                 (-18, 33, 6, 7, 6, 7), (17, 32, -6, 7, 6, 7)]
        branches = [(1, 0, 1)]
    for dx, cy, dz, rx, ry, rz in lobes:
        m |= pmask(g, cx + dx, cy, cz + dz, rx, ry, rz, p=2.7)
    m &= g.Y >= top - 3
    # limbs: thick stepped diagonal columns from the trunk top up into the crown (5 to 6 studs thick)
    def limb(x0, z0, y0, steps, dx2, dz2, w):
        """Column w wide that moves one stud sideways every dx2 / dz2 steps of height (0 = straight)."""
        for i in range(steps):
            x = int(x0 + (i // dx2 if dx2 > 0 else (i // -dx2) * -1 if dx2 < 0 else 0))
            z = int(z0 + (i // dz2 if dz2 > 0 else (i // -dz2) * -1 if dz2 < 0 else 0))
            g.box(x - w // 2, y0 + i, z - w // 2, x - w // 2 + w, y0 + i + 1, z - w // 2 + w, "bark")
    if variant == "A":     # three heavy limbs fanning out under the crown
        limb(cx - 2, cz, top - 4, 16, -2, 0, 5)
        limb(cx + 2, cz, top - 4, 16, 2, 0, 5)
        limb(cx, cz - 2, top - 2, 12, 0, -2, 4)
    elif variant == "B":   # a true fork: the trunk splits in two 6 stud limbs that lean apart into twin crowns
        limb(cx - 3, cz, top - 6, 24, -2, 0, 7)
        limb(cx + 3, cz, top - 6, 22, 2, 0, 7)
        g.box(int(cx - hw - 1), top - 8, int(cz - hw), int(cx + hw + 1), top - 2, int(cz + hw), "bark")   # the crotch
    else:
        limb(cx - 2, cz, top - 3, 14, -2, 0, 5)
        limb(cx + 2, cz, top - 3, 14, 2, 0, 5)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=6.0, seed=11, under=3)
    if variant == "C":  # hollow: a dark arched door with a bark frame on the front, and a big stub with a leaf tuft
        z0 = int(cz - hw - 3)
        g.box(int(cx - 3), 0, z0, int(cx + 3), 8, z0 + 3, "bark.shade")
        g.box(int(cx - 2), 0, z0, int(cx + 2), 6, z0 + 3, "ink")
        g.box(int(cx - 1), 6, z0, int(cx + 1), 7, z0 + 3, "ink")
        x0 = int(cx + hw)
        g.box(x0, 15, int(cz - 2), x0 + 7, 19, int(cz + 2), "bark")
        m2 = pmask(g, x0 + 9, 22, cz, 5, 4, 5, p=2.7)
        g.fill(m2, "leaf")
        g.paint(g.exposed_top() & m2, "leaf.light")
