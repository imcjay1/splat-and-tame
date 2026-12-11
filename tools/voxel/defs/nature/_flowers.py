"""Flowers, grass tufts, reeds, lily pads, ferns, sunflowers (F tier, 0.25 stud voxels, except the sunflower at 0.5).
Every flower is a hand-drawn voxel form: a stem, leaves, and a head with a clear silhouette (daisy disc, tulip cup,
bell, spike). Functions take absolute grid positions so clusters can combine them."""
from __future__ import annotations

import numpy as np


def col(g, x, y0, y1, z, role):
    for y in range(y0, y1):
        g.set(x, y, z, role)


def rect(g, x0, x1, y, z0, z1, role):
    for x in range(x0, x1):
        for z in range(z0, z1):
            g.set(x, y, z, role)


def leaf(g, x, y, z, dx, dz, n, role="leaf", tip="leaf.light"):
    """A blade of n cells leaving the stem along (dx, dz), rising one voxel every second cell."""
    for i in range(n):
        yy = y + (i + 1) // 2
        g.set(x + dx * (i + 1), yy, z + dz * (i + 1), tip if i == n - 1 else role)


def daisy(g, x, z, h, petal="flower_b", centre="leaf_alt", leaf_role="leaf"):
    col(g, x, 0, h, z, leaf_role)
    leaf(g, x, max(1, h // 3), z, 1, 0, 3, leaf_role)
    leaf(g, x, max(2, h // 2), z, 0, -1, 3, leaf_role)
    # 5 x 5 octagon head, the centre cell raised
    for dx in range(-2, 3):
        for dz in range(-2, 3):
            if abs(dx) + abs(dz) <= 3:
                g.set(x + dx, h, z + dz, petal)
    for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        g.set(x + dx, h + 1, z + dz, centre)
    g.set(x, h + 2, z, centre)


def tulip(g, x, z, h, petal="flower_a", tip="flower_a.light", leaf_role="leaf"):
    col(g, x, 0, h, z, leaf_role)
    leaf(g, x, 1, z, 1, 0, 4, leaf_role)
    leaf(g, x, 1, z, -1, 0, 4, leaf_role)
    rect(g, x - 1, x + 1, h, z - 1, z + 1, petal.replace("light", "shade") if False else petal)
    for yy in range(h + 1, h + 4):  # 4 x 4 cup, corners cut at the bottom of the cup
        for dx in range(-2, 2):
            for dz in range(-2, 2):
                corner = abs(dx + 0.5) > 1 and abs(dz + 0.5) > 1
                if corner and yy == h + 1:
                    continue
                g.set(x + dx, yy, z + dz, tip if yy == h + 3 else petal)
    # notched rim: four single-cell points
    for dx in (-2, 1):
        for dz in (-2, 1):
            g.set(x + dx, h + 4, z + dz, tip)


def bell(g, x, z, h, bell_role="flower_b", leaf_role="leaf", side=1):
    """Arching stem (a harebell): up, over, and down to the right, with three hanging bells, each a 2 x 2 neck on a
    1 voxel pedicel flaring to a 4 x 4 lip with its corners cut."""
    col(g, x, 0, h + 1, z, leaf_role)
    leaf(g, x, 1, z, -side, 0, 3, leaf_role)
    ys = {}
    for i in range(1, 12):
        yy = h + 1 - (0 if i <= 3 else 1 if i <= 7 else 2)
        ys[i] = yy
        g.set(x + side * i, yy, z, leaf_role)
    for i in (2, 6, 10):
        px = x + side * i
        top = ys[i] - 1
        g.set(px, top, z, leaf_role)                        # pedicel
        rect(g, px - 1, px + 1, top - 1, z - 1, z + 1, bell_role)
        rect(g, px - 1, px + 1, top - 2, z - 1, z + 1, bell_role)
        for dx in range(-2, 2):
            for dz in range(-2, 2):
                if abs(dx + 0.5) > 1 and abs(dz + 0.5) > 1:
                    continue
                g.set(px + dx, top - 3, z + dz, bell_role + ".light")


def spike(g, x, z, h, role="flower_a", light="flower_a.light", leaf_role="leaf"):
    """Tall flower spike (lupin): a stem, long base leaves, and a tapering column of florets in 2-voxel bands."""
    col(g, x, 0, h, z, leaf_role)
    col(g, x - 1, 0, h // 2, z, leaf_role)
    for dx, dz, n in ((1, 0, 5), (-1, 0, 5), (0, 1, 4), (0, -1, 4)):
        leaf(g, x, 0, z, dx, dz, n, leaf_role)
    y0 = h // 2
    for y in range(y0, h + 3):
        t = (y - y0) / max(1, (h + 2 - y0))
        r = 2 if t < 0.35 else (1 if t < 0.8 else 0)
        c = light if ((y - y0) // 2) % 2 else role
        for dx in range(-r, r + 1):
            for dz in range(-r, r + 1):
                if r == 2 and abs(dx) + abs(dz) > 3:
                    continue
                g.set(x + dx, y, z + dz, c)
    g.set(x, h + 3, z, light)


def tuft(g, cx, cz, n=6, hmax=6, spread=3.0, seed=0, shade_base=True):
    """Spiky grass tuft: blades 1 voxel wide, tall in the middle and shorter outside, tips leaning outwards."""
    rng = np.random.default_rng(g.seed + seed)
    base = [(0, 0, hmax), (-1, 0, hmax - 2), (1, 1, hmax - 1), (0, -1, hmax - 2), (-2, 1, hmax - 3), (2, -1, hmax - 3), (1, -2, hmax - 4)]
    for i, (dx, dz, h) in enumerate(base[:n]):
        x, z = int(cx + dx), int(cz + dz)
        lean_x = 0 if dx == 0 else (1 if dx > 0 else -1)
        lean_z = 0 if dz == 0 else (1 if dz > 0 else -1)
        for y in range(h):
            r = "leaf.shade" if y < 1 else ("leaf.light" if y >= h - 2 else "leaf")
            ox, oz = (lean_x, lean_z) if y >= h - 2 and h > 3 else (0, 0)
            g.set(x + ox, y, z + oz, r)
    return


def reeds(g, cx, cz, hmax, heads=2):
    """Cattail reeds: tall thin stalks spread apart (so each reads), a few with a brown cattail head, plus low blades."""
    stalks = [(0, 0, hmax), (-3, 2, hmax - 3), (3, -2, hmax - 2), (2, 3, hmax - 6), (-2, -3, hmax - 5), (-4, -1, hmax - 8)]
    for i, (dx, dz, h) in enumerate(stalks):
        x, z = int(cx + dx), int(cz + dz)
        col(g, x, 0, h, z, "leaf")
        g.set(x, 0, z, "leaf.shade")
        if i < heads:
            col(g, x, h - 4, h, z, "bark")
            col(g, x - 1, h - 3, h - 1, z, "bark.shade") if False else None
            g.set(x, h, z, "bark.shade")
            g.set(x, h + 1, z, "bark.shade")
            g.set(x, h + 2, z, "leaf.light")
        else:
            g.set(x, h, z, "leaf.light")
    for dx, dz in ((4, 1), (-5, 0), (1, 5), (-1, -5), (5, -3)):  # low bending blades
        x, z = int(cx + dx), int(cz + dz)
        col(g, x, 0, 3, z, "leaf")
        sx = 1 if dx > 0 else -1 if dx < 0 else 0
        sz = 1 if dz > 0 and abs(dz) > abs(dx) else -1 if dz < 0 and abs(dz) > abs(dx) else 0
        g.set(x + sx, 3, z + sz, "leaf.light")
        g.set(x + sx * 2, 2, z + sz * 2, "leaf.light")


def sunflower_head(g, cx, cz, hy, tilt=0):
    """Vertical disc facing -Z: 9 voxel petal ring, brown seed disc, lighter petals alternating at 0.5 stud voxels."""
    for dx in range(-5, 5):
        for dy in range(-5, 5):
            d = (dx + 0.5) ** 2 + (dy + 0.5) ** 2
            if d <= 20.5:
                ring = d > 11.5
                for dz in range(0, 2):
                    z = int(cz - 2 - tilt + dz)
                    if ring:
                        role = "leaf_alt.light" if (dx * 3 + dy * 5) % 4 == 0 else "leaf_alt"
                    else:
                        role = "bark" if d > 5 else "bark.shade"
                    g.set(int(cx + dx), hy + dy, z, role)
    # seed disc bulges one voxel to the front
    for dx in range(-2, 2):
        for dy in range(-2, 2):
            if (dx + 0.5) ** 2 + (dy + 0.5) ** 2 <= 5.5:
                g.set(int(cx + dx), hy + dy, int(cz - 3 - tilt), "bark.shade")


def small_flower(g, x, z, h, petal, centre, kind="plus"):
    """Patch flower: 1 voxel stem, a plus head (kind plus), or a cup (kind cup) with a different coloured centre."""
    col(g, x, 0, h, z, "leaf")
    if kind == "plus":
        for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            g.set(x + dx, h, z + dz, petal)
        g.set(x, h, z, centre)
        g.set(x, h + 1, z, centre)
    else:  # cup: 3 x 3 ring one voxel high with the centre raised
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                g.set(x + dx, h, z + dz, petal)
        g.set(x, h + 1, z, centre)


def leaf_mat(g, spots, h=2):
    """Low leaf pads 3 x 3 at each spot: the green the flowers stand in."""
    for x, z in spots:
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                if abs(dx) + abs(dz) < 2 or (x + z) % 2:
                    g.set(x + dx, 0, z + dz, "leaf.shade")
                    if dx == 0 or dz == 0:
                        g.set(x + dx, 1, z + dz, "leaf")
        g.set(x, 1, z, "leaf.light")


PATCH = {  # (x, z, height, kind) hand-placed per variant
    "A": [(3, 4, 3, "plus"), (8, 3, 4, "plus"), (12, 5, 3, "cup"), (5, 9, 4, "cup"), (10, 10, 3, "plus"), (3, 13, 3, "plus"), (13, 13, 4, "plus")],
    "B": [(4, 3, 4, "cup"), (9, 5, 3, "plus"), (12, 3, 3, "plus"), (3, 9, 3, "plus"), (8, 11, 4, "cup"), (13, 10, 3, "plus"), (6, 14, 3, "plus"), (12, 14, 4, "plus")],
    "C": [(3, 3, 3, "plus"), (7, 4, 4, "plus"), (12, 4, 3, "plus"), (4, 8, 4, "cup"), (9, 8, 3, "plus"), (13, 9, 4, "cup"), (3, 13, 4, "plus"), (8, 13, 3, "plus"), (12, 14, 3, "plus")],
    "D": [(8, 3, 4, "cup"), (4, 6, 3, "plus"), (12, 6, 3, "plus"), (8, 8, 5, "cup"), (3, 11, 4, "plus"), (13, 11, 3, "plus"), (6, 13, 3, "plus"), (10, 13, 4, "plus")],
}
PATCH_COL = {"A": ("flower_a", "leaf_alt"), "B": ("leaf_alt", "flower_a"), "C": ("flower_b", "flower_a"), "D": ("roof.light", "trim")}


def patch(g, variant):
    pts = PATCH[variant]
    leaf_mat(g, [(x, z) for x, z, *_ in pts])
    a, b = PATCH_COL[variant]
    for i, (x, z, h, kind) in enumerate(pts):
        small_flower(g, x, z, h, a if i % 3 else "flower_b" if variant != "C" else "leaf_alt.light", b, kind)


def lily(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2

    def pad(px, pz, r, notch):
        for x in range(W):
            for z in range(D):
                dx, dz = x + 0.5 - px, z + 0.5 - pz
                if dx * dx + dz * dz <= r * r:
                    if notch and dx > 0 and abs(dz) < dx * 0.35:
                        continue
                    g.set(x, 0, z, "leaf.shade" if (x * 7 + z * 3) % 11 == 0 else "leaf")
        g.set(int(px), 0, int(pz), "leaf.light")
    if variant == "A":
        pad(cx, cz, 5.6, True)
    elif variant == "B":
        pad(cx - 1, cz, 5.2, True)
        for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            g.set(int(cx - 1 + dx), 1, int(cz + dz), "flower_b" if abs(dx) + abs(dz) < 2 else "trim")
        for dx, dz in ((0, 0),):
            g.set(int(cx - 1), 2, int(cz), "leaf_alt")
            g.set(int(cx - 1), 1, int(cz), "leaf_alt")
    else:
        pad(cx - 2.6, cz - 1.6, 3.6, True)
        pad(cx + 2.4, cz + 1.8, 3.4, False)


def fern(g, variant):
    """Radial fern: 6 arching fronds, each a spine with alternate leaflets; the centre crown stays low."""
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    dirs = [(1, 0), (0, 1), (-1, 0), (0, -1), (1, 1), (-1, -1)] if variant == "A" else \
           [(1, 0), (0, 1), (-1, 0), (0, -1), (1, -1), (-1, 1), (1, 1)]
    for k, (dx, dz) in enumerate(dirs):
        n = 5 if k < 4 else 4
        for i in range(1, n + 1):
            x, z = cx + dx * i, cz + dz * i
            y = min(H - 3, 1 + (i * 2 // 3) if i < 4 else 3 - (i - 4))
            g.set(x, max(0, y), z, "leaf.light" if i == n else "leaf")
            if i % 2 == 0 and i < n:  # leaflets stand out sideways
                g.set(x - dz, max(0, y - 1), z + dx, "leaf")
                g.set(x + dz, max(0, y - 1), z - dx, "leaf")
    g.box(cx - 1, 0, cz - 1, cx + 1, 2, cz + 1, "leaf.shade")
