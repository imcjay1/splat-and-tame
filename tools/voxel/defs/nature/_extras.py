"""Nature v2 extras: logs and hay with character, willow, pine, birch, dead tree, palm, vine wall, clover, toadstool ring,
leaf scatter, bramble, hedge corner and end, rock arch, pebbles, cattail and lily clusters."""
from __future__ import annotations

import math

import numpy as np

from _helpers_nature import ball, moss_cap, octa, pmask, rbox, seg, shade_foliage, trunk
from _flowers import col, rect
from voxkit import noise


# ---- logs -------------------------------------------------------------------------------------------------------
def bracket(g, x, y, z, role="flower_b", w=3):
    """Shelf fungus stuck on a side: a flat 3 x 1 x 2 plate with a darker underside."""
    for i in range(w):
        g.set(x + i, y, z, role)
        g.set(x + i, y, z - 1, role)
        g.set(x + i, y - 1, z, role + ".shade")


def mini_mush(g, x, z, y, cap_r=2.5, role="roof", light="roof.light", stem_h=2):
    for yy in range(y, y + stem_h):
        g.set(x, yy, z, "trim")
        g.set(x + 1, yy, z, "trim")
        g.set(x, yy, z + 1, "trim")
        g.set(x + 1, yy, z + 1, "trim")
    m = octa(g, x + 1, z + 1, y + stem_h, y + stem_h + 2, cap_r, None, cut=1)
    g.fill(m, role)
    g.paint(g.exposed_top() & m, light)
    g.set(x + 1, y + stem_h + 1, z + 1, "trim") if cap_r >= 2.5 else None


def log_v(g, variant):
    W, H, D = g.shape
    cz = D / 2
    R = 4.6
    cy = 4.6
    dy, dz = np.abs(g.Y + 0.5 - cy), np.abs(g.Z + 0.5 - cz)
    body = (dy <= R) & (dz <= R) & (dy + dz <= R + 2.4) & (g.Y < 10)
    m = body.copy()
    if variant == "B":     # hollow: a 2.5 radius tunnel the whole way through, dark inside
        tun = (dy <= 2.6) & (dz <= 2.6) & (dy + dz <= 3.8)
        m &= ~tun
    if variant == "C":     # broken at +X, with a splintered stepped end
        m &= ~((g.X >= W - 6) & (g.Y >= 7 - (g.X - (W - 6)) // 1) & (g.Z > cz - 1))
        m &= g.X < W - 1
    g.fill(m, "bark")
    # bark: long grain streaks, pale scuffs and a knot
    grain = ((g.Y * 2 + g.Z) % 4 == 0) & (noise.hash3(g.X // 3, g.Y, g.Z, g.seed) < 0.85)
    g.paint(m & grain, "bark.shade")
    g.paint(m & ((g.Y * 2 + g.Z + 2) % 4 == 0) & (noise.hash3(g.X // 2, g.Y, g.Z, g.seed + 5) < 0.28), "bark.light")
    kx = int(W * 0.42)
    for dx in (0, 1):
        for dyy in (0, 1):
            zz = int(np.where(m[kx + dx, 4 + dyy, :])[0].min()) if m[kx + dx, 4 + dyy, :].any() else None
            if zz is not None:
                g.set(kx + dx, 4 + dyy, zz, "bark.dark")
    # end grain at -X (and +X unless broken): pale ring, growth rings, dark core or tunnel
    for side in ((0, 1),) + (((W - 2, W),) if variant != "C" else ()):
        e = m & (g.X >= side[0]) & (g.X < side[1])
        g.paint(e, "wood.light")
        g.paint(e & (dy <= 3.2) & (dz <= 3.2) & (dy + dz <= 4.6), "wood")
        g.paint(e & (dy <= 2.0) & (dz <= 2.0) & (dy + dz <= 3.0), "wood.light")
    if variant == "B":     # dark rim around the tunnel mouths so the hollow reads from far away
        mouth = m & (dy <= 3.8) & (dz <= 3.8) & (dy + dz <= 5.0) & ((g.X <= 2) | (g.X >= W - 3))
        g.paint(mouth, "bark.dark")
    top = g.exposed_top() & m
    g.paint(top & (g.X > 2), "bark")
    if variant in ("A", "B"):
        moss_cap(g, m & (g.X > 3) & (g.X < W - 4), "grass", "grass.light", depth=1, seed=2, scale=3.0, threshold=0.5, drip=1)
    if variant == "A":     # branch stub and a bracket fungus
        g.box(int(W * 0.66), 9, int(cz - 1), int(W * 0.66) + 3, 12, int(cz + 1), "bark")
        g.box(int(W * 0.66), 12, int(cz - 1), int(W * 0.66) + 2, 13, int(cz + 1), "bark.shade")
        zf = int(np.where(m[int(W * 0.25), 3, :])[0].min())
        bracket(g, int(W * 0.25), 4, zf - 1, "flower_b")
        bracket(g, int(W * 0.25) + 1, 6, zf - 1, "flower_b")
    if variant == "B":     # a red toadstool pair on top near the end and a bracket on the side
        mini_mush(g, int(W * 0.72), int(cz - 1), 10, 2.5, "roof", "roof.light", 3)
        mini_mush(g, int(W * 0.72) + 4, int(cz), 10, 1.5, "roof", "roof.light", 1)
        zf = int(np.where(m[int(W * 0.3), 3, :])[0].min())
        bracket(g, int(W * 0.3), 3, zf - 1, "flower_b")
    if variant == "C":     # stub and a cluster of three toadstools at the foot
        g.box(int(W * 0.3), 9, int(cz - 1), int(W * 0.3) + 3, 12, int(cz + 2), "bark")
        g.box(int(W * 0.3) + 1, 12, int(cz), int(W * 0.3) + 3, 13, int(cz + 2), "bark.shade")
        for ox, cr, st in ((0, 2.5, 3), (4, 2.0, 2), (8, 1.5, 1)):
            mini_mush(g, int(W * 0.5) + ox, int(cz - 1) + (ox % 3), 10, cr, "flower_a", "flower_a.light", st)


# ---- hay --------------------------------------------------------------------------------------------------------
def hay_v(g, variant):
    W, H, D = g.shape
    rng = np.random.default_rng(g.seed)

    def bale(x0, y0, z0, x1, y1, z1, bands=2, along="x"):
        m = rbox(g, x0, y0, z0, x1, y1, z1, "path", corner=1)
        n = noise.hash3(g.X, g.Y, g.Z // 2, g.seed + 1)
        g.paint(m & (n < 0.22), "path.shade")
        g.paint(m & (n > 0.84), "path.light")
        g.paint(m & g.exposed_top(), "path.light")
        for i in range(bands):
            pos = x0 + (x1 - x0) * (i + 1) // (bands + 1) if along == "x" else z0 + (z1 - z0) * (i + 1) // (bands + 1)
            if along == "x":
                g.paint(m & (g.X == pos), "bark")
            else:
                g.paint(m & (g.Z == pos), "bark")
        return m

    def wisps(m, n, seed):
        r = np.random.default_rng(g.seed + seed)
        idx = np.argwhere(g.exposed_side() & m)
        for i in r.choice(len(idx), size=min(n, len(idx)), replace=False):
            x, y, z = idx[i]
            for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + dx < W and 0 <= z + dz < D and not g.solid[x + dx, y, z + dz]:
                    g.set(x + dx, y, z + dz, "path.light")
                    g.set(x + dx * 2, max(0, y - 1), z + dz * 2, "path.light") if (i % 2) else None
                    break

    if variant == "A":     # single bale with loose straw sticking out and a little spill at the foot
        m = bale(1, 0, 3, W - 1, 11, D - 3)
        wisps(m, 14, 4)
        for x, z, h in ((0, 1, 2), (3, 0, 1), (W - 2, 2, 2), (W - 4, D - 1, 1)):
            g.box(x, 0, z, x + 2, h, z + 2, "path.light")
    elif variant == "B":   # stack of three: two on the ground side by side, one across the top
        m = bale(0, 0, 0, W // 2 - 1, 7, D, bands=2, along="z")
        m |= bale(W // 2 + 1, 0, 0, W, 7, D, bands=2, along="z")
        m |= bale(3, 7, 2, W - 3, 14, D - 2, bands=2)
        wisps(m, 14, 5)
    else:                  # round bale lying down, concentric end rings, loose hay at the base
        cy, cz = 6.5, D / 2
        dy, dz = np.abs(g.Y + 0.5 - cy), np.abs(g.Z + 0.5 - cz)
        rr = np.sqrt(dy ** 2 + dz ** 2)
        m = (rr <= 6.4) & (g.X >= 2) & (g.X < W - 2)
        g.fill(m, "path")
        g.paint(m & (g.exposed_top()), "path.light")
        g.paint(m & (noise.hash3(g.X, g.Y, g.Z, g.seed + 2) < 0.2), "path.shade")
        for xe in (2, W - 3):
            e = m & (g.X == xe)
            g.paint(e & (rr <= 6.4) & (rr > 5), "path.shade")
            g.paint(e & (rr <= 5) & (rr > 3.4), "path.light")
            g.paint(e & (rr <= 3.4) & (rr > 1.8), "path.shade")
            g.paint(e & (rr <= 1.8), "path.light")
        for xb in (6, W - 7):
            g.paint(m & (g.X == xb), "bark")
        for x, z, h in ((0, 1, 2), (1, D - 4, 3), (W - 4, 0, 2), (W - 3, D - 3, 2)):
            g.box(x, 0, z, x + 3, h, z + 3, "path.light")


# ---- willow -----------------------------------------------------------------------------------------------------
def willow(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    lean = {"A": 0, "B": 3, "C": -2}[variant]
    top = 14
    trunk(g, cx + lean * 0.3, cz, 0, 10, 3, flare=2, flare_h=2)
    seg(g, (cx + lean * 0.3, 9, cz), (cx + lean, top + 4, cz), 5, "bark", taper=1)
    if variant == "B":
        seg(g, (cx + 1, 11, cz), (cx - 6, top + 10, cz), 3, "bark")
    # dome crown, quantised to 2 voxel blocks like the other trees
    c = {"A": [(0, 27, 0, 12.5, 6.5, 12.5), (0, 33, 0, 9, 5.5, 9), (0, 38, 0, 5, 3.5, 5)],
         "B": [(lean, 27, 0, 11.5, 6, 11.5), (-5, 32, 2, 8, 6, 8), (6, 33, -2, 7, 5, 7), (1, 38, 0, 5, 3.5, 5)],
         "C": [(lean, 26, 0, 12.5, 5, 12.5), (0, 32, 0, 8.5, 6, 8.5), (-1, 38, 1, 4.5, 3.5, 4.5)]}[variant]
    m = np.zeros(g.shape, bool)
    for dx, cy, dz, rx, ry, rz in c:
        m |= pmask(g, cx + dx, cy, cz + dz, rx, ry, rz, p=2.7, q=2)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.5, seed=6)
    # weeping curtains: 2 x 2 strands hanging from the rim of the crown, long ones between short ones
    rng = np.random.default_rng(g.seed + 11)
    bottoms = {}
    for ang in range(0, 360, 12 if variant != "C" else 20):
        a = math.radians(ang)
        if variant == "B" and 100 < ang < 200:
            continue    # open side shows the trunk
        for r in (12.5, 10.5, 8.5):
            x, z = int(cx + math.sin(a) * r) - 1, int(cz - math.cos(a) * r) - 1
            ys = np.where(m[min(W - 1, max(0, x + 1)), :, min(D - 1, max(0, z + 1))])[0]
            if not len(ys):
                continue
            y0 = int(ys.min())
            length = int(rng.integers(15, 24)) if r > 11 else int(rng.integers(9, 17))
            if variant == "C":
                length = int(rng.integers(12, 24)) if (ang // 22) % 2 == 0 else int(rng.integers(4, 9))
            for dy in range(1, length + 1):
                role = "leaf.light" if dy == length else ("leaf.shade" if dy > length * 0.6 else "leaf")
                for dx in range(2):
                    for dz in range(2):
                        g.set(x + dx, y0 - dy, z + dz, role)
            break


# ---- pine -------------------------------------------------------------------------------------------------------
PINE = {  # tiers (h, r) bottom to top, in voxels per size class; trunk height; widths scale with class
    "S": dict(W=14, H=26, trunk=(3, 1.5), A=[(2, 6.5), (2, 5.5), (2, 4.5), (2, 3.5), (2, 2.5), (2, 1.5), (3, 0.9)],
              B=[(2, 5.5), (2, 5), (2, 4.2), (2, 3.5), (2, 2.8), (2, 2.0), (2, 1.5), (3, 0.9)],
              C=[(3, 6.6), (3, 5.2), (3, 3.8), (2, 2.4), (3, 1.2)]),
    "M": dict(W=22, H=42, trunk=(5, 2.5), A=[(3, 10.5), (3, 9), (3, 7.5), (3, 6.2), (3, 5), (3, 3.8), (3, 2.5), (4, 1.2)],
              B=[(3, 8.5), (3, 8), (3, 7), (3, 6.2), (3, 5.4), (3, 4.6), (3, 3.6), (3, 2.6), (4, 1.4)],
              C=[(4, 10.8), (4, 8.6), (4, 6.4), (4, 4.4), (3, 2.4), (3, 1.2)]),
    "L": dict(W=34, H=64, trunk=(8, 3.5), A=[(4, 16.5), (4, 14.5), (4, 12.5), (4, 10.5), (4, 8.8), (4, 7.2), (4, 5.6), (4, 4.0), (4, 2.6), (5, 1.4)],
              B=[(4, 13), (4, 12), (4, 11), (4, 9.8), (4, 8.6), (4, 7.4), (4, 6.2), (4, 5.0), (4, 3.8), (4, 2.6), (5, 1.4)],
              C=[(5, 16.5), (5, 13.5), (5, 10.5), (5, 7.5), (4, 5), (4, 3), (4, 1.4)]),
}


def pine(g, size, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    spec = PINE[size]
    th, thw = spec["trunk"]
    trunk(g, cx, cz, 0, th + 3, thw, flare=1, flare_h=2)
    m = np.zeros(g.shape, bool)
    y = th
    for i, (h, r) in enumerate(spec[variant]):
        # a skirt: widest at the bottom layer, stepping in by 1 for the upper layer(s)
        for k in range(h):
            rr = r - (1 if k >= h - 1 and h > 2 else 0) - (0.5 if k == h - 2 and h > 3 else 0)
            off = 0
            if variant == "C":      # leaning tip
                off = 0.4 * i
            m |= octa(g, cx + off, cz, y + k, y + k + 1, max(0.9, rr), None, cut=max(1, int(rr * 0.5)))
        y += h
    g.fill(m, "leaf.shade")
    top = g.exposed_top() & m
    g.paint(m, "leaf.shade")
    n = noise.value3d(g.shape, 3.0, g.seed + 3)
    g.paint(m & (n > 0.6), "leaf")
    g.paint(top, "leaf")
    g.paint(top & (n > 0.5), "leaf.light")
    below = np.zeros(g.shape, bool)
    below[:, 1:, :] = ~g.solid[:, :-1, :]
    g.paint(m & below, "leaf.dark")
    g.set(int(cx + 0.4 * len(spec[variant])) if False else int(cx), min(H - 1, y - 1), int(cz), "leaf.light")


# ---- birch ------------------------------------------------------------------------------------------------------
def birch(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    lean = {"A": 0, "B": 0, "C": 4}[variant]
    top = {"A": 20, "B": 26, "C": 18}[variant]
    seg(g, (cx, 0, cz), (cx + lean, top, cz), 3, "trim", taper=0)
    g.box(int(cx - 3), 0, int(cz - 2), int(cx + 3), 1, int(cz + 2), "trim")
    # bark marks: short dark dashes, staggered
    for y in range(2, top, 3):
        for z in (int(cz - 1), int(cz + 1)) if False else (int(cz - 2),):
            xs = int(cx + lean * y / top)
            if y % 6 == 2:
                g.set(xs - 1, y, int(cz - 2), "bark.dark")
                g.set(xs, y, int(cz - 2), "bark.dark")
            else:
                g.set(xs, y, int(cz - 2), "bark.dark")
    # side bark marks on the +X face too
    for y in range(4, top, 5):
        xs = int(cx + lean * y / top) + 2
        g.set(xs, y, int(cz), "bark.dark")
        g.set(xs, y + 1, int(cz), "bark.dark")
    puffs = {"A": [(0, 28, 0, 6, 4.5, 6), (-5, 24, 2, 4.5, 3.5, 4.5), (5, 25, -2, 4.5, 3.5, 4.5), (1, 33, 1, 4, 3.5, 4), (-3, 31, -3, 3.5, 3, 3.5)],
             "B": [(0, 34, 0, 5.5, 5, 5.5), (-4, 29, 2, 4, 3.5, 4), (4, 30, -1, 4, 3.5, 4), (0, 40, 1, 3.5, 3.5, 3.5), (-3, 36, -3, 3, 3, 3), (3, 37, 3, 3, 3, 3)],
             "C": [(lean, 23, 0, 7, 4.5, 7), (lean + 6, 20, 2, 4.5, 3.5, 4.5), (lean - 6, 25, -1, 4.5, 3.5, 4.5)]}[variant]
    m = np.zeros(g.shape, bool)
    for dx, cy, dz, rx, ry, rz in puffs:
        m |= pmask(g, cx + dx, cy, cz + dz, rx, ry, rz, p=2.6, q=2)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.0, seed=2)
    # a couple of side branches into the puffs
    seg(g, (cx + lean * 0.7, int(top * 0.7), cz), (cx + lean * 0.7 - 5, int(top * 0.7) + 4, cz), 2, "trim")
    seg(g, (cx + lean * 0.8, int(top * 0.8), cz), (cx + lean * 0.8 + 5, int(top * 0.8) + 3, cz), 2, "trim")


# ---- dead tree --------------------------------------------------------------------------------------------------
def dead_tree(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    trunk(g, cx, cz, 0, 8, 3, "bark", "bark.dark", flare=3, flare_h=3, streak=2)
    for sx, sz in ((1, 0), (-1, 0), (0, 1), (0, -1)):  # gnarled root claws
        for i in range(4):
            r = 5 + i
            x0, z0 = int(cx + sx * r - 1), int(cz + sz * r - 1)
            g.box(x0, 0, z0, x0 + 2, max(1, 3 - i // 2), z0 + 2, "bark.dark")
    if variant == "A":     # candelabra: three arms fork twice
        seg(g, (cx, 7, cz), (cx - 1, 20, cz), 5, "bark", taper=2)
        seg(g, (cx - 1, 18, cz), (cx - 9, 31, cz), 3, "bark", taper=1)
        seg(g, (cx - 1, 18, cz), (cx + 8, 33, cz), 3, "bark", taper=1)
        seg(g, (cx - 1, 14, cz), (cx - 7, 21, cz + 6), 2, "bark")
        seg(g, (cx - 9, 29, cz), (cx - 12, 37, cz), 2, "bark")
        seg(g, (cx + 8, 31, cz), (cx + 6, 39, cz), 2, "bark")
        seg(g, (cx - 9, 28, cz), (cx - 5, 36, cz - 2), 2, "bark")
    elif variant == "B":   # leaning, gnarled, one stub arm and a broken top
        seg(g, (cx, 7, cz), (cx + 6, 22, cz), 5, "bark", taper=1)
        seg(g, (cx + 6, 21, cz), (cx + 3, 34, cz), 4, "bark", taper=2)
        seg(g, (cx + 5, 19, cz), (cx - 7, 25, cz), 3, "bark", taper=1)
        seg(g, (cx - 7, 25, cz), (cx - 8, 31, cz), 2, "bark")
        seg(g, (cx + 4, 28, cz), (cx + 12, 33, cz), 2, "bark")
        g.box(int(cx + 1), 34, int(cz - 1), int(cx + 5), 36, int(cz + 1), "bark.light")   # splintered tip
    else:                  # lightning split: a tall half and a jagged short half, hollow between
        seg(g, (cx - 3, 7, cz), (cx - 4, 36, cz), 5, "bark", taper=1)
        seg(g, (cx + 3, 7, cz), (cx + 3, 18, cz), 5, "bark")
        for i, hh in enumerate((18, 20, 19, 22)):
            g.box(int(cx + 1 + i), 18, int(cz - 2), int(cx + 2 + i), hh, int(cz + 2), "bark.light")
        seg(g, (cx - 4, 30, cz), (cx - 11, 35, cz), 3, "bark")
        seg(g, (cx - 4, 24, cz), (cx + 6, 30, cz), 2, "bark")
        g.box(int(cx - 1), 9, int(cz - 3), int(cx + 2), 14, int(cz - 1), "ink")   # the hollow
    # weathered look: pale streaks and dark seams on everything made of bark
    m = g.is_("bark")
    n = noise.hash3(g.X, g.Y // 2, g.Z, g.seed + 41)
    g.paint(m & (n < 0.16), "bark.dark")
    g.paint(m & (n > 0.88), "bark.light")


# ---- palm puff --------------------------------------------------------------------------------------------------
def palm(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2

    def one(px, pz, h, lean, w, fronds, cr):
        seg(g, (px, 0, pz), (px + lean * 0.35, h * 0.5, pz), w + 1, "bark", taper=0)
        seg(g, (px + lean * 0.35, h * 0.5, pz), (px + lean, h, pz), w, "bark", taper=1)
        # ring marks on the trunk
        for y in range(2, h, 3):
            xs = int(px + lean * (y / h) ** 1.4)
            g.box(xs - w // 2, y, int(pz - w // 2), xs - w // 2 + w, y + 1, int(pz - w // 2) + w, "bark.shade")
        tx, ty = px + lean, h
        crown = pmask(g, tx, ty + 2, pz, 5.5, 3.5, 5.5, p=2.6, q=2)
        g.fill(crown, "leaf")
        for k in range(fronds):
            a = 2 * math.pi * k / fronds + 0.3
            dx, dz = math.cos(a), math.sin(a)
            L = 14 if k % 2 else 12
            for i in range(1, L + 1):
                t = i / L
                y = int(round(ty + 3 + 4 * math.sin(math.pi * min(1, t * 0.75)) - 7.0 * t * t))
                x, z = int(round(tx + dx * i)), int(round(pz + dz * i))
                for sx in range(-1, 2):
                    for sz in range(-1, 2):
                        if abs(sx) + abs(sz) <= (1 if i > L - 3 else 2) and (abs(sx * dz - sz * dx) <= 1.6):
                            g.set(x + sx, y, z + sz, "leaf.light" if (i == L or sx * dx + sz * dz > 0 and i > L - 3) else "leaf")
                g.set(x, y - 1, z, "leaf.shade")
        top = g.exposed_top() & g.is_("leaf")
        g.paint(top, "leaf.light")
        # coconuts: 3 x 3 x 3 clusters under the crown
        for ox, oz in ((-2, 0), (2, 1), (0, -2)):
            for dx in range(3):
                for dz in range(3):
                    for dy in range(2):
                        g.set(int(tx + ox) - 1 + dx, ty - 1 - dy, int(pz + oz) - 1 + dz, "bark.dark" if dy else "bark")
    if variant == "A":
        one(cx, cz, 22, 0, 3, 7, 4)
    elif variant == "B":
        one(cx - 4, cz, 24, 9, 3, 6, 4)
    else:
        one(cx - 5, cz, 17, -3, 3, 6, 3)
        one(cx + 5, cz + 1, 25, 5, 3, 7, 4)
