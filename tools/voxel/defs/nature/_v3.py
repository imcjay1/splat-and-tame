"""Nature v3: giant sunflower set-piece, Puff Tree root pieces (arch, wall, tunnel) and the rebuilt Pine M / L.
T tier pieces (1 stud voxels). Root bark matches L_GreatPuffTree: bark.light base, bark ridges, bark.shade crevices and
undersides."""
from __future__ import annotations

import math

import numpy as np

from _helpers_nature import octa, pmask, seg, trunk
from voxkit import noise


# ---- generic helpers ----------------------------------------------------------------------------------------------------
def tube(g, pts, rads, role=None, squash=1.0, step=0.5):
    """Union of spheres along a polyline (pts = [(x, y, z)], rads per point, linearly interpolated). squash < 1 flattens
    the underside to a root-like ellipse. Returns the mask; fills it with `role` when given."""
    pts = [np.array(p, float) for p in pts]
    m = np.zeros(g.shape, bool)
    W, H, D = g.shape
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        n = max(1, int(np.linalg.norm(b - a) / step))
        for k in range(n + 1):
            t = k / n
            c = a + (b - a) * t
            r = rads[i] + (rads[i + 1] - rads[i]) * t
            x0, x1 = max(0, int(c[0] - r - 1)), min(W, int(c[0] + r + 2))
            y0, y1 = max(0, int(c[1] - r * squash - 1)), min(H, int(c[1] + r * squash + 2))
            z0, z1 = max(0, int(c[2] - r - 1)), min(D, int(c[2] + r + 2))
            if x1 <= x0 or y1 <= y0 or z1 <= z0:
                continue
            X = np.arange(x0, x1)[:, None, None] + 0.5
            Y = np.arange(y0, y1)[None, :, None] + 0.5
            Z = np.arange(z0, z1)[None, None, :] + 0.5
            d = ((X - c[0]) / r) ** 2 + ((Y - c[1]) / (r * squash)) ** 2 + ((Z - c[2]) / r) ** 2
            m[x0:x1, y0:y1, z0:z1] |= d <= 1.0
    if role:
        g.fill(m, role)
    return m


def bark_paint(g, mask, seed=0):
    """L_GreatPuffTree bark: light base, ridges, crevices, shaded undersides and lit tops."""
    g.paint(mask, "bark.light")
    n = noise.value3d(g.shape, 2.4, g.seed + 11 + seed)
    h = noise.hash3(g.X, g.Y // 2, g.Z, g.seed + 3 + seed)
    g.paint(mask & (n > 0.55) & (h < 0.8), "bark")
    g.paint(mask & (n < 0.22) & (h < 0.6), "bark.shade")
    below = np.zeros(g.shape, bool)
    below[:, 1:, :] = ~g.solid[:, :-1, :]
    below[:, 0, :] = False
    g.paint(mask & below, "bark.shade")
    g.paint(mask & g.exposed_top(), "bark.light")


# ---- giant sunflower ------------------------------------------------------------------------------------------------------
def disc_head(g, c, n, R, petals=12):
    """A sunflower head with its face along the unit vector n: petal ring with scalloped tips (two tones), a domed seed disc
    with a spiral of two browns, and green sepals behind."""
    n = np.array(n, float)
    n /= np.linalg.norm(n)
    up = np.array([0, 1, 0.0]) if abs(n[1]) < 0.9 else np.array([1, 0, 0.0])
    u = np.cross(up, n)
    u /= np.linalg.norm(u)
    v = np.cross(n, u)
    P = np.stack([g.X + 0.5 - c[0], g.Y + 0.5 - c[1], g.Z + 0.5 - c[2]], axis=-1)
    a = P @ n
    pu, pv = P @ u, P @ v
    r = np.hypot(pu, pv)
    th = np.arctan2(pv, pu)
    Rd = R * 0.58
    tip = R + 1.4 * (np.sin(petals * th) > 0.15)
    pet = (np.abs(a - 0.2) <= 0.9) & (r > Rd - 1.0) & (r <= tip)
    idx = np.floor((th + math.pi) / (2 * math.pi) * petals).astype(int)
    g.fill(pet, "leaf_alt")
    g.paint(pet & (idx % 2 == 0), "leaf_alt.light")
    g.paint(pet & (r > R - 1.2) & (idx % 2 == 1), "leaf_alt")
    dome = 2.2 * (1 - (r / Rd) ** 2)
    seeds = (r <= Rd) & (a >= -1.0) & (a <= dome + 0.8)
    g.fill(seeds, "bark")
    sp = (np.floor(r / 1.4) + np.floor((th + math.pi) / (2 * math.pi) * 3)) % 2
    g.paint(seeds & (sp == 0), "bark.shade")
    g.paint(seeds & (r < 1.6), "bark.dark")
    sep = (a >= -3.0) & (a < -0.9) & (r <= Rd + 1.4 - 0.5 * (-a - 0.9))
    g.fill(sep & ~g.solid, "leaf")
    g.paint(sep & (r > Rd * 0.8), "leaf.shade")


def giant_leaf(g, base, d, L, w, droop):
    """A broad leaf off the stem: d = (dx, dz) unit direction, L long, w wide at the belly, drooping at the tip."""
    dx, dz = d
    px, pz = -dz, dx
    for i in range(1, L + 1):
        t = i / L
        y = base[1] + int(round(2.2 * math.sin(t * math.pi * 0.7) - droop * t * t))
        ww = max(1, int(round(w * math.sin(math.pi * min(1.0, t * 0.85 + 0.12)))))
        for k in range(-ww, ww + 1):
            x = int(round(base[0] + dx * i + px * k * 0.7))
            z = int(round(base[2] + dz * i + pz * k * 0.7))
            role = "leaf.light" if (k == 0 or i == L) else ("leaf.shade" if abs(k) == ww and ww > 1 else "leaf")
            g.set(x, y, z, role)
            g.set(x, y - 1, z, "leaf.shade") if abs(k) < ww and t > 0.3 else None


def sunflower_giant(g, v):
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    # a rosette of ground leaves
    for k in range(6):
        a = k * math.pi / 3 + 0.3
        giant_leaf(g, (cx, 1, cz), (math.cos(a), math.sin(a)), 7, 2, 2)
    if v == "A":      # upright, face tilted a little down toward the viewer (-Z)
        top = 21
        stem = [(cx, 0, cz), (cx, 9, cz + 1), (cx, 17, cz + 2), (cx, top, cz + 2)]
        tube(g, stem, [3.0, 2.3, 2.0, 1.8], "leaf")
        giant_leaf(g, (cx + 2, 8, cz + 1), (1, 0), 8, 3, 3)
        giant_leaf(g, (cx - 2, 12, cz + 1), (-1, 0), 8, 3, 3)
        giant_leaf(g, (cx, 15, cz), (0.7, 0.7), 6, 2, 2)
        disc_head(g, (cx, top + 4.5, cz - 2.5), (0, -0.2, -1), 9.5)
    elif v == "B":    # nodding: the stem arches over and the head hangs face down-forward
        pts = [(cx - 3, 0, cz), (cx - 3, 10, cz), (cx - 1, 20, cz + 1), (cx + 5, 24, cz), (cx + 8, 20, cz - 1)]
        tube(g, pts, [3.0, 2.4, 2.1, 1.9, 1.8], "leaf")
        giant_leaf(g, (cx - 3, 6, cz), (-1, 0.2), 8, 3, 3)
        giant_leaf(g, (cx - 3, 11, cz), (1, -0.3), 7, 3, 3)
        giant_leaf(g, (cx - 2, 15, cz), (-0.6, 0.8), 6, 2, 2)
        disc_head(g, (cx + 8, 15.5, cz - 4), (0.15, -0.55, -0.82), 9.0)
    else:             # twin: a tall big head and a smaller one on a side stem facing sideways
        stem = [(cx - 2, 0, cz), (cx - 2, 10, cz), (cx - 1, 19, cz + 1), (cx - 1, 21, cz + 1)]
        tube(g, stem, [3.0, 2.3, 2.0, 1.8], "leaf")
        tube(g, [(cx - 2, 7, cz), (cx + 3, 11, cz), (cx + 6, 14, cz - 1)], [1.8, 1.6, 1.5], "leaf")
        giant_leaf(g, (cx - 2, 7, cz), (-1, 0.3), 8, 3, 3)
        giant_leaf(g, (cx - 2, 13, cz), (-0.5, 0.85), 6, 3, 3)
        giant_leaf(g, (cx + 3, 11, cz), (0.6, 0.8), 5, 2, 2)
        disc_head(g, (cx - 1, 25.5, cz - 2.5), (0, -0.15, -1), 7.5)
        disc_head(g, (cx + 8, 17.5, cz - 3), (0.45, -0.1, -0.9), 6.0)
    g.paint(g.is_("leaf") & g.exposed_top(), "leaf.light")


# ---- roots ----------------------------------------------------------------------------------------------------------------
def root_arch(g, v):
    W, H, D = g.shape
    zc = D / 2
    m = np.zeros(g.shape, bool)

    def arch(x0, x1, top, z, r_end, r_mid, wob=0.0, n=14):
        pts, rad = [], []
        for i in range(n + 1):
            t = i / n
            s = math.sin(math.pi * t)
            pts.append((x0 + (x1 - x0) * t, -1.0 + (top + 1.0) * s ** 0.8, z + wob * math.sin(t * 5.0)))
            rad.append(r_mid + (r_end - r_mid) * (1 - s) ** 1.5)
        return tube(g, pts, rad, None, squash=0.85)

    if v == "A":      # one grand arch with a small low arch behind and splayed foot roots
        m |= arch(3, W - 3, H - 5, zc, 7.0, 4.8, wob=1.2)
        m |= arch(10, 26, 12, zc - 6, 3.6, 2.8, wob=0.8)
        for x0, dx in ((3, -1), (W - 3, 1)):
            m |= tube(g, [(x0, 1.5, zc), (x0 + dx * 4, 1.0, zc + 5), (x0 + dx * 8, 0.0, zc + 7)], [5.5, 3.6, 2.2], None, 0.7)
    elif v == "B":    # two arches crossing at different heights, like interlocked hoops
        m |= arch(2, W - 8, H - 4, zc - 2, 6.2, 4.4, wob=1.5)
        m |= arch(8, W - 2, H - 10, zc + 4, 5.6, 4.0, wob=-1.5)
        m |= tube(g, [(W / 2, H - 12, zc + 1), (W / 2, H - 20, zc + 1)], [3.0, 3.6], None, 0.9)
    else:             # tall asymmetric arch whose far leg is a stack of three smaller roots, with hanging tendrils
        m |= arch(3, W - 8, H - 4, zc, 7.0, 4.6, wob=1.0)
        for j, (xo, h2) in enumerate(((W - 5, 9), (W - 2, 6), (W - 10, 7))):
            m |= tube(g, [(xo, 0.5, zc - 3 + 3 * j), (xo + 1, h2, zc - 2 + 3 * j), (xo - 3, h2 + 2, zc - 1 + 3 * j)], [4.4, 3.2, 2.6], None, 0.85)
    g.fill(m, "bark")
    bark_paint(g, m, seed=1)
    # hanging tendrils under the span: 1 x 1 roots of two tones
    rng = np.random.default_rng(g.seed + 4)
    for x in range(6, W - 6, 3):
        col_ = np.where(m[x, :, int(zc)])[0]
        if len(col_) and col_.min() > 4:
            y = int(col_.min())
            for dy in range(1, int(rng.integers(3, 7))):
                g.set(x, y - dy, int(zc), "bark.shade")
    leaf = None


def root_wall(g, v):
    W, H, D = g.shape
    zc = D / 2
    m = np.zeros(g.shape, bool)
    n = 7
    for i in range(n):
        x = 3.5 + (W - 7) * i / (n - 1)
        if v == "A":
            top = H - 3 - (i % 3) * 2.5
        elif v == "B":
            top = 9 + (i % 2) * 2.5
        else:
            top = H - 2 - abs(i - n + 1) * 1.2
        if v == "B" and 3 <= i <= 4:
            continue      # open window under an arch
        z = zc + (2.0 if i % 2 else -2.0) + (3 * math.sin(i * 0.9 + 1) if v == "C" else 0)
        pts = [(x, -1, z), (x + 1.2 * math.sin(i), top * 0.45, z - 1.4 * (i % 2 - 0.5)), (x - 0.8 + 1.5 * (i % 3 - 1), top, z)]
        m |= tube(g, pts, [4.2, 3.6, 2.6], None, 0.95)
    # straps: roots lashing the bundle together
    for hh, sg in ((5, 1), (11, -1)):
        if hh < H - 4:
            m |= tube(g, [(1.5, hh, zc - 3 * sg), (W / 3, hh + 1.2, zc + 3 * sg), (2 * W / 3, hh - 0.5, zc - 3 * sg), (W - 1.5, hh + 1, zc + 3 * sg)],
                      [2.2, 2.4, 2.4, 2.2], None, 1.0)
    if v == "B":      # arch over the window
        m |= tube(g, [(W / 2 - 6.5, 0, zc), (W / 2 - 4, 9, zc), (W / 2, 12.5, zc), (W / 2 + 4, 9, zc), (W / 2 + 6.5, 0, zc)],
                  [2.6, 2.3, 2.0, 2.3, 2.6], None, 0.9)
    if v == "C":      # a burl with a dark knothole
        bx = int(W * 0.35)
        kn = tube(g, [(bx, 8, zc - 4.2)], [3.6], None, 1.0)
        m |= kn
    g.fill(m, "bark")
    bark_paint(g, m, seed=2)
    if v == "C":
        hole = tube(g, [(int(W * 0.35), 8, zc - 5.2)], [1.9], None, 1.2)
        g.paint(hole, "bark.dark")


def root_tunnel(g, v):
    W, H, D = g.shape
    cx = W / 2
    X, Y, Z = g.X + 0.5, g.Y + 0.5, g.Z + 0.5
    bend = {"A": 0.0, "B": 3.2, "C": 0.0}[v] * np.sin(Z / D * math.pi * 1.4)
    xx = np.abs(X - cx - bend)
    outer = (xx / 10.6) ** 2.6 + (Y / 13.5) ** 2.6 <= 1.0
    inner = (xx / 5.2) ** 2.6 + (Y / 7.6) ** 2.6 <= 1.0
    m = outer & ~inner
    # ribs: thick arches every 8 studs
    ribs = np.zeros(g.shape, bool)
    for z in range(3, D, 8):
        zb = z + 0.5
        bx = cx + 3.2 * (math.sin(zb / D * math.pi * 1.4) if v == "B" else 0.0)
        pts = [(bx - 8.0, -1, zb), (bx - 8.4, 7, zb), (bx - 5.5, 12, zb), (bx, 14, zb), (bx + 5.5, 12, zb), (bx + 8.4, 7, zb), (bx + 8.0, -1, zb)]
        ribs |= tube(g, pts, [3.0, 3.3, 3.0, 2.8, 3.0, 3.3, 3.0], None, 0.9)
    ribs &= ~inner
    m |= ribs
    if v == "C":      # a skylight with light slipping through, and splayed foot roots at both mouths
        sky = (np.hypot(xx, Z - D / 2) <= 3.2) & (Y > 8)
        m &= ~sky
        for zf, sg in ((1, -1), (D - 2, 1)):
            for xs in (-1, 1):
                m |= tube(g, [(cx + xs * 9, 2.5, zf - sg * 1), (cx + xs * 11, 1.5, zf + sg * 3), (cx + xs * 11.5, 0.2, zf + sg * 5.5)], [3.2, 2.2, 1.4], None, 0.7)
    m &= ~inner
    g.fill(m, "bark")
    bark_paint(g, m, seed=3)
    # the inside stays dark and mossy-warm: crevices everywhere, light only on the rib faces
    inside = m & ((xx / 6.4) ** 2.6 + (Y / 8.8) ** 2.6 <= 1.0)
    g.paint(inside, "bark.shade")
    g.paint(inside & (noise.hash3(g.X, g.Y, g.Z, g.seed + 9) < 0.3), "bark")
    # hanging root fringes at the mouths
    rng = np.random.default_rng(g.seed + 6)
    for zf in (0, D - 1):
        for x in range(int(cx - 4), int(cx + 5), 2):
            col_ = np.where(m[x, :, zf])[0]
            if len(col_):
                y = int(col_.max()) if False else int(np.where(inner[x, :, min(D - 1, zf)] == False)[0].min()) if False else None


# ---- pines (M and L), rebuilt so A / B / C are clearly different --------------------------------------------------------------
def _skirt(g, cx, cz, y0, h, r_bot, r_top, role="leaf.shade", rzs=1.0):
    m = np.zeros(g.shape, bool)
    for k in range(h):
        r = r_bot + (r_top - r_bot) * (k / max(1, h - 1))
        m |= octa(g, cx, cz, y0 + k, y0 + k + 1, max(0.9, r), None, cut=max(1, int(r * 0.5)), rz=max(0.9, r * rzs))
    return m


def pine2(g, size, v):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    M = size == "M"
    hw = 2 if M else 3
    top = H - 2
    m = np.zeros(g.shape, bool)
    if v == "A":      # layered: separate drooping skirts with the trunk showing between them
        tiers = [(4, 4, 10.5, 6.0), (10, 4, 9.0, 5.0), (16, 4, 7.4, 4.0), (22, 4, 5.8, 3.0), (28, 4, 4.2, 2.0), (33, 3, 2.4, 0.9)] if M else \
                [(6, 6, 16.0, 9.0), (14, 6, 14.0, 7.5), (22, 6, 12.0, 6.5), (30, 6, 10.0, 5.5), (38, 6, 8.0, 4.4), (45, 5, 5.5, 2.8), (51, 4, 3.0, 0.9)]
        trunk(g, cx, cz, 0, tiers[-1][0] + 1, hw, flare=1, flare_h=2)
        for y0, h, rb, rt in tiers:
            m |= _skirt(g, cx, cz, y0, h, rb, rt)
    elif v == "B":    # windswept: continuous boughs sliding toward +X, long on the lee side, a slim crooked tip
        lean = 5.0 if M else 8.0
        n = 7 if M else 9
        y = 3 if M else 5
        rmax = 8.5 if M else 13.0
        hh = 5 if M else 6
        for i in range(n):
            t = i / (n - 1)
            off = lean * t ** 1.5
            r = rmax * (1 - t) ** 0.9 + 1.0
            m |= _skirt(g, cx + off + 0.18 * r, cz, y, hh, r + 0.6, r * 0.62, rzs=0.72)
            y += hh - (1 if i % 2 else 0)
        seg(g, (cx, 0, cz), (cx + lean * 0.5, y * 0.55, cz), int(hw * 2), "bark", taper=1)
        seg(g, (cx + lean * 0.5, y * 0.55, cz), (cx + lean, y, cz), int(hw * 1.4), "bark", taper=0)
        top = y
    else:             # broken top: a normal cone to 62 percent, then a splintered bare trunk and dead boughs
        n = 5 if M else 7
        y = 3 if M else 4
        hh = 5 if M else 6
        rmax = 10.5 if M else 16.0
        for i in range(n):
            t = i / n
            r = rmax * (1 - t * 0.78)
            m |= _skirt(g, cx, cz, y, hh, r, r * 0.55)
            y += hh - 1
        trunk(g, cx, cz, 0, y + (4 if M else 6), hw, flare=1, flare_h=2)
        tt = y + (4 if M else 6)
        for dx in range(-int(hw), int(hw)):
            for dz in range(-int(hw), int(hw)):
                hgt = tt + int(noise.hash3(np.array(dx + 50), np.array(0), np.array(dz + 50), g.seed) * (5 if M else 8))
                for yy in range(tt, hgt):
                    g.set(int(cx) + dx, yy, int(cz) + dz, "bark.light" if yy >= hgt - 1 else "bark")
        for yy, ang in ((tt - 1, 0.6), (tt + 2, 3.4), (tt + 1, 5.2)):
            for k in range(int(hw) + 1, int(hw) + (5 if M else 7)):
                g.set(int(cx + math.cos(ang) * k), int(yy + (k - hw) // 3), int(cz + math.sin(ang) * k), "bark.dark")
    if v != "B" and v != "C":
        pass
    g.fill(m, "leaf.shade")
    topm = g.exposed_top() & m
    nn = noise.value3d(g.shape, 3.0, g.seed + 3)
    g.paint(m & (nn > 0.6), "leaf")
    g.paint(topm, "leaf")
    g.paint(topm & (nn > 0.5), "leaf.light")
    below = np.zeros(g.shape, bool)
    below[:, 1:, :] = ~g.solid[:, :-1, :]
    g.paint(m & below, "leaf.dark")
    if v == "B":
        trunk(g, cx, cz, 0, 4, hw, flare=1, flare_h=2)
