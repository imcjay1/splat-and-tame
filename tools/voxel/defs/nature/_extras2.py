"""Nature v2 extras, part two: vine wall, clover, toadstool ring, leaf scatter, bramble, hedge corner and end, rock arch,
pebbles, cattail cluster and lily-pad cluster."""
from __future__ import annotations

import math

import numpy as np

from _helpers_nature import ball, moss_cap, octa, pmask, rbox, seg, shade_foliage
from _extras import mini_mush
from _flowers import col, rect
from voxkit import noise


# ---- flowering vine wall (a low stone wall wrapped in ivy and blooms) -------------------------------------------------
def vinewall(g, v):
    W, H, D = g.shape
    m = rbox(g, 0, 0, 1, W, H - 3, D - 1, "stone", corner=1, top=1)
    g.paint(m & g.exposed_top(), "stone")
    n = noise.hash3(g.X // 2, g.Y // 2, g.Z, g.seed + 3)
    g.paint(m & (n < 0.2), "stone.shade")
    g.paint(m & (g.Y % 4 == 3), "stone.shade")
    # ivy skin: a 1 voxel leaf layer on both faces and the top, grown from the base in patches
    fn = noise.value3d(g.shape, 3.5, g.seed + 9)
    cover = {"A": 0.42, "B": 0.55, "C": 0.34}[v]
    for z in (0, D - 1):
        face = (g.Z == z) & (g.Y < H - 3) & (g.X >= 1) & (g.X < W - 1)
        grow = fn > (cover + 0.012 * g.Y)
        g.fill(face & grow, "leaf")
        g.paint(face & grow & (fn > 0.7), "leaf.light")
        g.paint(face & grow & (fn < 0.5), "leaf.shade")
    top = (g.Y == H - 3) & (g.Z >= 1) & (g.Z < D - 1) & (g.X >= 1) & (g.X < W - 1)
    g.fill(top & (fn > 0.38), "leaf")
    g.paint(top, "leaf.light")
    # tall tangle on top
    rng = np.random.default_rng(g.seed + 21)
    for _ in range(5 if v != "B" else 3):
        cx = int(rng.integers(3, W - 3))
        r = float(rng.uniform(2.0, 3.2))
        mm = pmask(g, cx, H - 3.0, D / 2, r, 2.2, D / 2 - 0.5, p=2.6, q=1)
        shade_foliage(g, mm | g.solid & False, "leaf", "leaf.light", "leaf.shade", clump=2.5, seed=cx)
    if v == "A":      # pink and white blooms, 2 x 2, scattered over the face
        spots = [(3, 4), (7, 7), (11, 3), (14, 6), (17, 4), (5, 8), (10, 9), (15, 9)]
        for i, (x, y) in enumerate(spots):
            for z in (0, D - 1):
                if g.is_("leaf")[x, y, z] or g.is_("leaf.light")[x, y, z] or g.is_("leaf.shade")[x, y, z] or True:
                    r = "flower_a" if i % 2 else "flower_b"
                    for dx in range(2):
                        for dy in range(2):
                            g.set(x + dx, y + dy, z, r)
                    g.set(x, y, z, "trim")
    elif v == "B":    # wisteria: hanging bloom curtains of three tones from the top rim
        for x in range(2, W - 2, 3):
            for z in (0, D - 1):
                L = int(rng.integers(5, 10))
                for dy in range(L):
                    role = "flower_a.light" if dy < 2 else ("flower_a" if dy < L - 2 else "flower_a.shade")
                    g.set(x, H - 3 - dy, z, role)
                    g.set(x + 1, H - 3 - dy - (1 if dy > 1 else 0), z, role)
    else:             # climbing roses: big 3 x 3 heads on stems
        for i, (x, y) in enumerate(((4, 5), (10, 8), (15, 4), (7, 3), (13, 9))):
            for z in (0, D - 1):
                for dx in range(3):
                    for dy in range(3):
                        if abs(dx - 1) + abs(dy - 1) <= 1 or (dx, dy) == (1, 1):
                            g.set(x + dx, y + dy, z, "flower_a" if (dx, dy) != (1, 1) else "flower_a.light")


# ---- clover patch -----------------------------------------------------------------------------------------------------
def clover(g, v):
    W, H, D = g.shape
    # dark mat so the bright trefoils pop
    for x in range(W):
        for z in range(D):
            dx, dz = x + 0.5 - W / 2, z + 0.5 - D / 2
            if (abs(dx) / (W / 2)) ** 2.6 + (abs(dz) / (D / 2)) ** 2.6 <= 1.0:
                g.set(x, 0, z, "grass.shade" if (x // 2 + z // 2) % 3 else "leaf.shade")
    leaves = [(3, 4), (8, 3), (12, 5), (4, 9), (9, 8), (12, 11), (3, 13), (8, 13), (6, 6)]
    for i, (x, z) in enumerate(leaves):
        # trefoil: three 2 x 2 leaves (two flush, one raised behind) with a light centre
        for ox, oz, y, r in ((-1, 0, 1, "leaf"), (1, 0, 1, "leaf"), (0, -2, 2, "leaf.light")):
            for dx in range(2):
                for dz in range(2):
                    g.set(x + ox + dx, y, z + oz + dz, r)
        g.set(x, 2, z, "leaf.light")
        g.set(x, 1, z + 1, "leaf.shade")
    heads = {"A": [(5, 7), (11, 8), (8, 11)], "B": [(6, 6), (12, 9)], "C": [(8, 8)]}[v]
    hrole = {"A": ("trim", "flower_b"), "B": ("flower_a", "flower_a.light"), "C": ("trim", "flower_b")}[v]
    for x, z in heads:
        col(g, x, 1, 4, z, "leaf.light")
        for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            g.set(x + dx, 4, z + dz, hrole[0])
        g.set(x, 5, z, hrole[0])
        g.set(x + 1, 5, z, hrole[1]) if False else g.set(x, 4, z, hrole[1])
    if v == "C":    # lucky four-leaf clover: four big leaves round an accent centre
        x, z = 3, 3
        for ox, oz in ((-2, 0), (2, 0), (0, -2), (0, 2)):
            for dx in range(2):
                for dz in range(2):
                    g.set(x + ox + dx, 2, z + oz + dz, "leaf.light")
        g.set(x, 2, z, "accent")
        g.set(x + 1, 2, z + 1, "accent")


# ---- toadstool ring ---------------------------------------------------------------------------------------------------
def ring(g, v):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    # trampled grass ring
    for x in range(W):
        for z in range(D):
            r = math.hypot(x + 0.5 - cx, z + 0.5 - cz)
            if 10.5 <= r <= 14.5:
                g.set(x, 0, z, "grass.shade" if (x + z) % 3 == 0 else "grass")
    pals = {"A": [("roof", "roof.light")], "B": [("flower_b", "flower_b.light"), ("roof", "roof.light")],
            "C": [("leaf_alt", "leaf_alt.light"), ("flower_a", "flower_a.light")]}[v]
    n = {"A": 9, "B": 10, "C": 8}[v]
    sizes = {"A": (2.5, 2.0, 1.5), "B": (2.0, 2.5, 1.5), "C": (3.0, 2.0, 2.5)}[v]
    for i in range(n):
        a = 2 * math.pi * i / n + 0.2
        x, z = int(cx + 12.5 * math.cos(a)) - 1, int(cz + 12.5 * math.sin(a)) - 1
        cr = sizes[i % 3]
        p = pals[i % len(pals)]
        mini_mush(g, x, z, 1, cr, p[0], p[1], 2 + (i % 2))
        # spots: two trim dots on the cap top
        top = 1 + 2 + (i % 2)
        g.set(x + 1, top + 1, z + 1, "trim") if cr >= 2.5 else None
    if v == "C":  # one giant toadstool in the heart
        mini_mush(g, int(cx) - 1, int(cz) - 1, 1, 3.5, "roof", "roof.light", 4)


# ---- fallen leaves scatter ----------------------------------------------------------------------------------------------
def leaves_scatter(g, v):
    W, H, D = g.shape
    rng = np.random.default_rng(g.seed + 2)
    roles = {"A": [("roof", "roof.light"), ("flower_b", "roof.light"), ("path.shade", "path"), ("roof.light", "trim")],
             "B": [("flower_a", "flower_a.light"), ("roof.light", "trim"), ("flower_a.light", "trim"), ("path", "path.light")],
             "C": [("leaf", "leaf.light"), ("leaf.shade", "leaf"), ("leaf.light", "trim"), ("flower_b", "roof.light")]}[v]
    placed = []
    tries = 0
    while len(placed) < 12 and tries < 600:
        tries += 1
        x, z = int(rng.integers(2, W - 3)), int(rng.integers(2, D - 3))
        if (x - W / 2) ** 2 + (z - D / 2) ** 2 > (W / 2 - 2.5) ** 2:
            continue
        if any(abs(x - px) < 5 and abs(z - pz) < 5 for px, pz in placed):
            continue
        placed.append((x, z))
        r, vein = roles[len(placed) % len(roles)]
        if len(placed) % 2:     # big diamond leaf: 5 across with a vein and a stalk
            for dx in range(-2, 3):
                for dz in range(-2, 3):
                    if abs(dx) + abs(dz) <= 2:
                        g.set(x + dx, 0, z + dz, vein if dz == 0 else r)
            g.set(x + 3, 0, z, "bark")
            g.set(x + 4, 0, z, "bark")
        else:                   # small rounded leaf, 3 x 3 plus
            for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                g.set(x + dx, 0, z + dz, r if (dx, dz) != (0, 0) else vein)
        if len(placed) % 4 == 0:   # one lying across another
            g.set(x, 1, z, vein)
            g.set(x + 1, 1, z, r)


# ---- bramble ---------------------------------------------------------------------------------------------------------
def bramble(g, v):
    from _helpers_nature import fruit_dots
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    dome = {"A": (8.5, 5.5), "B": (6.5, 8.0), "C": (9.0, 5.0)}[v]
    m = pmask(g, cx, dome[1], cz, dome[0], dome[1], dome[0], p=2.7, q=2)
    m &= g.Y >= 0
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.0, seed=4)
    # arching canes that spring from the heart, swing out over the rim and root again at the ground
    n = {"A": 6, "B": 5, "C": 7}[v]
    for i in range(n):
        a = 2 * math.pi * i / n + 0.35
        dx, dz = math.cos(a), math.sin(a)
        top = int(dome[1] * 2 + 1) if v != "B" else int(dome[1] * 2 + 3)
        r1, r2 = dome[0] + 1.5, dome[0] + 4.5
        p1 = (cx + dx * r1 * 0.5, top, cz + dz * r1 * 0.5)
        p2 = (cx + dx * r1, top - 3, cz + dz * r1)
        p3 = (cx + dx * r2, 1, cz + dz * r2)
        for q0, q1 in ((p1, p2), (p2, p3)):
            seg(g, q0, q1, 2, "bark")
        g.paint(g.is_("bark"), "bark")
        # a small leaf tuft where the cane meets the ground
        for ox, oz in ((0, 0), (1, 0), (0, 1)):
            g.set(int(p3[0]) + ox, 1, int(p3[2]) + oz, "leaf.light")
    roles = {"A": ("roof", "roof.light"), "B": ("leaf_alt", "leaf_alt.light"), "C": ("flower_b", "flower_b.light")}[v]
    spots = [(a, y) for a, y in zip(range(15, 360, 40), (5, 8, 4, 7, 5, 9, 4, 6, 8))]
    fruit_dots(g, m, (cx, cz), roles[0], spots, size=3 if v != "C" else 2, protrude=1)
    # top berry clusters: a lit berry on each
    for k, (a, y) in enumerate(spots[:5]):
        pass
    if v == "C":    # white blossoms on top, 3 x 3 plus
        for ox, oz in ((-3, -2), (2, 3), (3, -3), (-2, 3)):
            ys = np.where(m[int(cx) + ox, :, int(cz) + oz])[0]
            if len(ys):
                y = int(ys.max()) + 1
                for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                    g.set(int(cx) + ox + dx, y, int(cz) + oz + dz, "trim")
                g.set(int(cx) + ox, y, int(cz) + oz, "accent")


# ---- hedge corner and end ----------------------------------------------------------------------------------------------
def _topiary(g, cx, cz, y0, v, base_r):
    """A: scalloped finial block, B: ball, C: stepped cone. Sits on the hedge top at y0."""
    if v == "B":
        return pmask(g, cx, y0 + 2.2, cz, base_r + 0.5, 2.7, base_r + 0.5, p=2.5, q=1)
    if v == "C":
        m = np.zeros(g.shape, bool)
        for k, r in enumerate((base_r + 0.2, base_r - 0.8, base_r - 1.6, 0.9)):
            m |= octa(g, cx, cz, y0 + k * 2, y0 + k * 2 + 2, max(0.9, r), None, cut=1)
        return m
    return rbox(g, int(cx - base_r + 0.5), y0, int(cz - base_r + 0.5), int(cx + base_r + 0.5), y0 + 2, int(cz + base_r + 0.5), None, corner=1) if False else (octa(g, cx, cz, y0, y0 + 2, base_r, None, cut=1))


def hedge_corner(g, v):
    W, H, D = g.shape
    arm = 6
    base = 8
    m = rbox(g, 0, 0, 0, W, base, arm, "leaf", corner=2) | rbox(g, 0, 0, 0, arm, base, D, "leaf", corner=2)
    # scallop bumps along both arms like the straight wall
    for x0 in (7, 12):
        m |= rbox(g, x0, base - 1, 0, x0 + 3, base + 1, arm, "leaf", corner=1)
    for z0 in (7, 12):
        m |= rbox(g, 0, base - 1, z0, arm, base + 1, z0 + 3, "leaf", corner=1)
    m |= octa(g, 3, 3, base - 1, base + 2, 3.6, None, cut=1)
    if v != "A":
        m |= _topiary(g, 3, 3, base + 1, v, 3.0)
    else:
        m |= octa(g, 3, 3, base + 1, base + 3, 2.2, None, cut=1)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.0, seed=2, under=1)


def hedge_end(g, v):
    W, H, D = g.shape
    base = 8
    m = rbox(g, 0, 0, 0, W, base, D, "leaf", corner=2)
    m |= pmask(g, 2.5, 4.0, D / 2, 5.0, 4.0, D / 2, p=2.4)   # rounded finishing end at -X
    m |= rbox(g, 4, base - 1, 0, 7, base + 1, D, "leaf", corner=1)
    if v == "A":
        m |= octa(g, 3.5, D / 2, base - 1, base + 2, 2.4, None, cut=1)
    else:
        m |= _topiary(g, 3.5, D / 2, base, v, 2.8)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.0, seed=3, under=1)


# ---- rock arch -----------------------------------------------------------------------------------------------------------
def arch(g, v):
    W, H, D = g.shape
    cx = W / 2
    body = rbox(g, 0, 0, 0, W, H - 2, D, "rock", corner=2) | rbox(g, 3, 0, 1, W - 3, H, D - 1, "rock", corner=2, top=1)
    if v == "A":
        rx, ry, ox = 6.5, 12.0, 0.0
    elif v == "B":
        rx, ry, ox = 5.0, 14.0, 2.5
        body |= rbox(g, W - 7, 0, 0, W + 0, 8, D, "rock", corner=2)
    else:
        rx, ry, ox = 7.5, 9.0, 0.0
    X, Y = g.X + 0.5, g.Y + 0.5
    hole = (((X - cx - ox) / rx) ** 2 + (Y / ry) ** 2 <= 1.0)
    # square off the bottom half of the opening so it reads as a doorway
    hole |= (np.abs(X - cx - ox) <= rx) & (Y < ry * 0.45)
    m = body & ~hole
    g.fill(m, "rock")
    # strata: horizontal bands in two shades, with a few big plates
    g.paint(m & ((g.Y // 3) % 2 == 1), "rock.shade")
    n = noise.value3d(g.shape, 3.0, g.seed + 4)
    g.paint(m & (n > 0.72), "rock.light")
    g.paint(g.exposed_top() & m, "rock.light")
    # underside of the lintel darkest
    g.paint(m & (np.roll(hole, 1, axis=1)), "rock.dark")
    moss_cap(g, m, "grass", "grass.light", depth=2, seed=3, scale=4.0, threshold=0.38, drip=2)
    # ivy and a flower tuft on the lintel, hanging moss on the opening edge
    for x in range(int(cx + ox - rx), int(cx + ox + rx), 3):
        ys = np.where(m[x, :, D // 2] & hole[x, :, D // 2].copy().__invert__())[0] if False else None
    for x in range(int(cx + ox - rx) + 1, int(cx + ox + rx) - 1, 2):
        col_hole = np.where(hole[x, :, D // 2])[0]
        if len(col_hole):
            ytop = int(col_hole.max()) + 1
            for dy in range(1, 3 + (x % 3)):
                g.set(x, ytop - dy, 1, "grass")
                g.set(x, ytop - dy, D - 2, "grass")
    ymax = H - 2
    for x, z in ((int(cx + ox) - 1, D // 2 - 1), (int(cx + ox) + 2, D // 2)):
        g.set(x, ymax, z, "flower_b")
        g.set(x, ymax - 1, z, "leaf")


# ---- pebbles ---------------------------------------------------------------------------------------------------------------
def pebbles(g, v):
    W, H, D = g.shape
    rng = np.random.default_rng(g.seed + 12)
    roles = [("stone", "stone.light"), ("rock", "rock.light"), ("stone.shade", "stone")]
    pts = []
    if v == "A":
        n, pw = 13, 0.5
    elif v == "B":
        n, pw = 15, 0.28
    else:
        n, pw = 12, 0.3
    tries = 0
    while len(pts) < n and tries < 600:
        tries += 1
        if v == "B":
            x, z = rng.normal(W / 2, 3.8), rng.normal(D / 2, 3.8)
        elif v == "C":
            t = rng.uniform(0, 1)
            x, z = 2 + t * (W - 5), D / 2 + 5 * math.sin(t * 5) + rng.normal(0, 1.5)
        else:
            x, z = rng.uniform(2, W - 4), rng.uniform(2, D - 4)
        w, d = int(rng.integers(2, 5)), int(rng.integers(2, 4))
        if not (1 <= x < W - w - 1 and 1 <= z < D - d - 1):
            continue
        if any(abs(x - px) < (w + pw_) * 0.8 and abs(z - pz) < (d + pd_) * 0.8 for px, pz, pw_, pd_ in pts):
            continue
        pts.append((x, z, w, d))
        x, z = int(x), int(z)
        h = int(rng.integers(1, 3)) + (1 if (w > 3 and d > 2) else 0)
        r = roles[len(pts) % 3]
        rbox(g, x, 0, z, x + w, h, z + d, r[0], corner=1, top=1 if h > 1 else 0)
        for dx in range(w):
            for dz in range(d):
                if g.solid[x + dx, h - 1, z + dz]:
                    g.set(x + dx, h - 1, z + dz, r[1] if (dx + dz) % 2 == 0 else r[0])
    if v == "C":    # grass sprigs between
        for i in range(8):
            x, z = int(rng.integers(1, W - 2)), int(rng.integers(1, D - 2))
            if not g.solid[x, 0, z]:
                col(g, x, 0, 2 + (i % 2), z, "grass")


# ---- cattail cluster --------------------------------------------------------------------------------------------------------
def cattail(g, v):
    W, H, D = g.shape
    rng = np.random.default_rng(g.seed + 14)
    n = {"A": 8, "B": 6, "C": 10}[v]
    for i in range(n):
        a = 2 * math.pi * i / n + 0.5
        r = (3 + (i % 3) * 3.5) if v != "B" else 3 + (i % 2) * 5
        x, z = int(W / 2 + math.cos(a) * r), int(D / 2 + math.sin(a) * r)
        hgt = int(H * 0.55 + (i * 7) % 11 + (4 if v == "C" else 0))
        hgt = min(hgt, H - 6)
        lean = int(math.cos(a) * 2) if v == "B" else 0
        for y in range(hgt):
            xs = x + (lean * y // hgt if hgt else 0)
            g.set(xs, y, z, "leaf")
            if y < 4:
                g.set(xs + 1, y, z, "leaf.shade")
        xs = x + lean
        # the dark brown head, 2 x 2, 5 tall, with a thin tip
        for y in range(hgt - 5, hgt):
            for dx in range(2):
                for dz in range(2):
                    g.set(xs + dx - 1 + (0), y, z + dz - 0, "bark.dark" if y == hgt - 5 else "bark")
        g.set(xs, hgt, z, "leaf.light")
        g.set(xs, hgt + 1, z, "leaf.light")
    # long blades round the base, arching
    nb = {"A": 7, "B": 5, "C": 9}[v]
    for i in range(nb):
        a = 2 * math.pi * i / nb + 0.1
        dx, dz = math.cos(a), math.sin(a)
        L = 9 + (i * 5) % 7 + (4 if v == "C" else 0)
        for k in range(L):
            t = k / L
            x = int(W / 2 + dx * (1 + k * 0.8))
            z = int(D / 2 + dz * (1 + k * 0.8))
            y = int(L * 0.7 * math.sin(t * 2.0)) if v != "B" else int(L * 0.5 * t)
            g.set(x, y, z, "leaf.light" if k > L - 3 else "leaf")
            g.set(x, y, z + 1, "leaf.shade") if k < L - 2 else None


# ---- lily pad cluster --------------------------------------------------------------------------------------------------------
def lilies(g, v):
    W, H, D = g.shape
    pads = {"A": [(10, 10, 6.5), (22, 12, 5.5), (14, 23, 5.5), (25, 24, 4.5)],
            "B": [(9, 9, 5.5), (21, 9, 4.5), (12, 21, 6.5), (24, 22, 5), (24, 15, 3.5)],
            "C": [(16, 16, 8.5), (6, 6, 3.5), (27, 6, 3.5), (6, 26, 3.5), (27, 26, 3.5)]}[v]

    def pad(px, pz, r, notch_dir):
        for x in range(W):
            for z in range(D):
                dx, dz = x + 0.5 - px, z + 0.5 - pz
                if dx * dx + dz * dz <= r * r:
                    ang = math.atan2(dz, dx)
                    if r > 3 and abs((ang - notch_dir + math.pi) % (2 * math.pi) - math.pi) < 0.18:
                        continue
                    ring_ = dx * dx + dz * dz > (r - 1.2) ** 2
                    g.set(x, 0, z, "leaf.light" if ring_ else ("leaf.shade" if (x * 5 + z * 3) % 13 == 0 else "leaf"))
    for i, (px, pz, r) in enumerate(pads):
        pad(px, pz, r, 0.8 + i)
    flowers = {"A": [(0, "flower_a"), (2, "flower_b")], "B": [(1, "flower_b")], "C": [(0, "flower_a")]}[v]
    for idx, role in flowers:
        px, pz, r = pads[idx]
        px, pz = int(px), int(pz)
        # lotus: ring of 8 petals on two levels with a bud centre
        for k, (dx, dz) in enumerate(((2, 0), (-2, 0), (0, 2), (0, -2), (1, 1), (-1, -1), (1, -1), (-1, 1))):
            g.set(px + dx, 1, pz + dz, role)
            g.set(px + dx, 2, pz + dz, role + ".light") if abs(dx) + abs(dz) == 2 and k < 4 else None
        for dx, dz in ((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (0, -1)):
            g.set(px + dx, 1, pz + dz, role + ".light")
        g.set(px, 2, pz, "trim")
        g.set(px, 3, pz, "trim")
    if v != "C":     # a closed bud on a stalk
        px, pz, r = pads[-1]
        px, pz = int(px), int(pz)
        col(g, px, 1, 4, pz, "leaf.light")
        for dy in range(3):
            g.set(px, 4 + dy, pz, "flower_a" if dy < 2 else "flower_a.light")
            g.set(px + 1, 4 + dy, pz, "flower_a")
