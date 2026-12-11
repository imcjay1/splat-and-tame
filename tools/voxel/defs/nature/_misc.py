"""Mushrooms, sunflowers, hedges, vines, logs, stumps, hay bales and flower clusters."""
from __future__ import annotations

import numpy as np

from _flowers import bell, daisy, leaf_mat, small_flower, spike, tulip
from _helpers_nature import octa, pmask, rbox, shade_foliage, trunk
from voxkit import noise


# ---- mushrooms --------------------------------------------------------------------------------------------------
CAP = {  # (y0, y1, half-width) in 16 wide x 20 tall units; stems are 10 tall so they show under the cap
    "A": [(10, 12, 6.4), (12, 14, 7.9), (14, 16, 7.0), (16, 18, 5.0), (18, 19.6, 2.6)],   # tall dome
    "B": [(10, 12, 5.0), (12, 14, 7.9), (14, 16, 7.4), (16, 17.6, 4.4)],                   # flat parasol
    "C": [(10, 12, 4.8), (12, 14, 6.8), (14, 16, 7.8), (16, 18, 6.0), (18, 19.6, 3.4)],    # round puff
}
SPOTS = {  # top spots on the cap in 16 wide units, 2 x 2 each; side spots as (angle, y)
    "A": dict(top=[(7, 6), (10, 9), (5, 10), (8, 8)], side=[(20, 13), (95, 14), (200, 13), (300, 14)]),
    "B": dict(top=[(6, 7), (10, 6), (8, 10), (11, 10)], side=[(40, 13), (160, 13), (280, 13)]),
    "C": dict(top=[(6, 6), (10, 9)], side=[(10, 14), (90, 15), (190, 14), (270, 15)]),
}
CAP_ROLE = {"A": ("roof", "roof.light", "roof.shade"), "B": ("flower_a", "flower_a.light", "roof"),
            "C": ("wood", "wood.light", "bark")}


def mini(g, x, z, base_y, w, role, light):
    g.box(x, base_y, z, x + 2, base_y + 3, z + 2, "trim")
    m = octa(g, x + 1, z + 1, base_y + 3, base_y + 5, w, None, cut=1)
    g.fill(m, role)
    g.paint(g.exposed_top() & m, light)


def mushroom(g, variant):
    W, H, D = g.shape
    k, kh = W / 16.0, H / 20.0
    cx, cz = W / 2, D / 2
    role, light, shade = CAP_ROLE[variant]
    # stem: a chunky column, narrower at the neck, with a skirt at the foot
    stem = octa(g, cx, cz, 0, int(round(11 * kh)), 2.5 * k, None, cut=1)
    stem |= octa(g, cx, cz, 0, max(1, int(round(2 * kh))), 3.1 * k, None, cut=1)
    g.fill(stem, "trim")
    g.paint(stem & (g.Y < max(1, int(round(2 * kh)))), "stone")
    g.paint(stem & (g.X < cx - 1.2 * k) & (g.Y > 2), "stone.light")
    g.paint(stem & ((g.Y + g.X // 2) % 5 == 0) & (g.Y > 3), "stone")
    cap = np.zeros(g.shape, bool)
    for y0, y1, r in CAP[variant]:
        cap |= octa(g, cx, cz, int(round(y0 * kh)), int(round(y1 * kh)), r * k, None, cut=max(1, int(round(r * k * 0.5))))
    g.fill(cap, role)
    top = g.exposed_top() & cap
    g.paint(top, light)
    low = cap & (g.Y == int(round(10 * kh)))
    g.paint(low, "trim.shade")            # gills under the cap
    below = np.zeros(g.shape, bool)
    below[:, 1:, :] = ~g.solid[:, :-1, :]
    g.paint(cap & below & ~low, shade)
    # spots: 2 x 2 cream squares, hand placed, on top and on the sides
    s = max(2, int(round(2 * k)))
    if variant != "C" or True:
        for sx, sz in SPOTS[variant]["top"]:
            x, z = int(sx * k), int(sz * k)
            ys = np.where(cap[x, :, z])[0]
            if len(ys):
                y = int(ys.max())
                for dx in range(s):
                    for dz in range(s):
                        if cap[x + dx, y, z + dz] and cap[x + dx, y, z + dz]:
                            g.set(x + dx, int(np.where(cap[x + dx, :, z + dz])[0].max()), z + dz, "trim")
        for ang, sy in SPOTS[variant]["side"]:
            a = np.radians(ang)
            dx, dz = np.sin(a), -np.cos(a)
            y = int(round(sy * kh))
            r = 0.0
            last = None
            while r < W:
                x, z = int(cx + dx * r), int(cz + dz * r)
                if 0 <= x < W and 0 <= z < D and cap[x, y, z]:
                    last = (x, z)
                elif last is not None:
                    break
                r += 0.5
            if last:
                x, z = last
                for t in range(s):
                    for u in range(s):
                        if abs(dx) >= abs(dz):
                            g.set(x, y + u, z + t, "trim")
                        else:
                            g.set(x + t, y + u, z, "trim")
    if variant == "B" and k <= 1.1:  # two toddlers under the cap
        mini(g, 1, 6, 0, 1.4, role, light)
        mini(g, 12, 3, 0, 1.4, role, light)


# ---- sunflower --------------------------------------------------------------------------------------------------
def sunflower(g, variant):
    from _flowers import sunflower_head
    W, H, D = g.shape
    cx, cz = W // 2, D // 2
    h = H - 6
    # thick 2 x 2 stem, with a slight forward bow on B (the head nods)
    for y in range(h):
        off = 0
        if variant == "B":
            off = -(y * 2 // max(1, h)) if y > h // 2 else 0
        for dx in (0, 1):
            for dz in (0, 1):
                g.set(cx - 1 + dx, y, cz - 1 + dz + off, "leaf.shade" if dx == 0 else "leaf")
    # root flare and two big leaves
    g.box(cx - 2, 0, cz - 1, cx + 2, 1, cz + 1, "leaf.shade")
    for (side, y0) in ((1, h // 3), (-1, h // 2 + 1)):
        for i in range(4):
            x = cx + (side * (2 + i)) - (1 if side < 0 else 0) + (0 if side > 0 else 0)
            for z in (cz - 1, cz):
                g.set(x, y0 + (i + 1) // 2, z, "leaf.light" if i == 3 else "leaf")
        for z in (cz - 1, cz):
            g.set(cx + side * 3 - (1 if side < 0 else 0), y0 + 1, z, "leaf")
    tilt = {"A": 0, "B": 2, "C": 0}[variant]
    sunflower_head(g, cx, cz, h + 1, tilt)
    if variant == "C":  # side bud on a short branch
        for i in range(3):
            g.set(cx + 2 + i, h // 2 + 2 + i // 2, cz - 1, "leaf")
            g.set(cx + 2 + i, h // 2 + 2 + i // 2, cz, "leaf")
        g.box(cx + 5, h // 2 + 3, cz - 1, cx + 7, h // 2 + 5, cz + 1, "leaf_alt")


# ---- hedge ------------------------------------------------------------------------------------------------------
def hedge(g, variant):
    W, H, D = g.shape
    base_h = H - 2
    m = rbox(g, 0, 0, 0, W, base_h, D, "leaf", corner=2)
    if variant == "A":      # soft scallops
        for x0 in (1, 6, 11):
            m |= rbox(g, x0, base_h - 1, 0, x0 + 4, H, D, "leaf", corner=1)
    elif variant == "B":    # battlements with slots
        for x0 in (0, 6, 12):
            m |= rbox(g, x0, base_h - 1, 0, x0 + 4, H + 1 if H + 1 <= g.H else H, D, "leaf", corner=1)
    else:                   # a taller round topiary ball in the middle and low shoulders
        m = rbox(g, 0, 0, 0, W, base_h - 2, D, "leaf", corner=2)
        m |= pmask(g, W / 2, H - 4.0, D / 2, 5, 4.4, D / 2 + 0.2, p=2.6)
        for x0 in (1, 12):
            m |= rbox(g, x0, base_h - 3, 0, x0 + 3, base_h - 1, D, "leaf", corner=1)
    shade_foliage(g, m, "leaf", "leaf.light", "leaf.shade", clump=3.0, seed=2, under=1)
    if variant == "B":      # flowering hedge: plus-shaped blooms flush on both faces
        for i, (x, y) in enumerate(((3, 5), (8, 3), (12, 5), (6, 6))):
            for z in (0, D - 1):
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    g.paint(g.X == x + dx, "flower_b") if False else None
                    if g.solid[x + dx, y + dy, z]:
                        g.set(x + dx, y + dy, z, "trim" if i % 2 else "flower_b")
                if g.solid[x, y, z]:
                    g.set(x, y, z, "flower_a")


# ---- vine -------------------------------------------------------------------------------------------------------
def vine(g, variant):
    """Hanging vine: a 1 x 2 voxel stem with drooping leaf blades (3 out, 2 down) in alternating pairs and a leaf tip."""
    W, H, D = g.shape
    cz = D // 2

    def strand(x, top, bottom, sway, tipflower=False, phase=0):
        for y in range(top, bottom - 1, -1):
            off = int(round(np.sin((top - y) / 4.0 + phase) * sway)) if sway else 0
            g.set(x + off, y, cz - 1, "leaf.shade")
            g.set(x + off, y, cz, "leaf")
            n = top - y
            if n % 4 == 2 and y > bottom + 3:
                s_ = 1 if (n // 4) % 2 == 0 else -1
                for i in range(1, 4):
                    xx = x + off + s_ * i
                    for z in (cz - 1, cz):
                        g.set(xx, y - (0 if i < 3 else 1), z, "leaf" if i < 3 else "leaf.light")
                for z in (cz - 1, cz):
                    g.set(x + off + s_ * 3, y - 2, z, "leaf.light")
        end = x + (int(round(np.sin((top - bottom) / 4.0 + phase) * sway)) if sway else 0)
        if tipflower:
            g.box(end - 1, bottom, cz - 1, end + 1, bottom + 2, cz + 1, "flower_a")
            g.set(end - 1, bottom + 2, cz - 1, "flower_b")
        else:
            g.set(end, bottom - 1 if bottom > 0 else bottom, cz, "leaf.light")
    cx = W // 2
    if variant == "A":
        strand(cx, H - 1, 1, 0)
    elif variant == "B":
        strand(cx, H - 1, 0, 1.6, True)
    else:
        strand(cx - 3, H - 1, 8, 0.8, phase=0.0)
        strand(cx + 3, H - 1, 4, 0.8, phase=2.0)
        strand(cx, H - 1, 1, 1.0, phase=4.0)


# ---- logs, stumps, hay ------------------------------------------------------------------------------------------
def log(g, variant):
    """Fallen log: a hexagonal 6 x 6 cross-section, ringed end grain, bark streaks along the grain, a branch stub
    and moss. B has a splintered broken end, C is shorter and tips up on a root."""
    W, H, D = g.shape
    cz = D / 2
    dy, dz = np.abs(g.Y + 0.5 - H / 2), np.abs(g.Z + 0.5 - cz)
    m = (dy <= 3) & (dz <= 3) & (dy + dz <= 4.5)
    if variant == "B":      # splintered end: a stepped diagonal break with two splinters
        cut = (g.X >= W - 5) & (g.Y >= (H - 1) - (W - 1 - g.X)) 
        m &= ~cut
        m |= ((g.X >= W - 4) & (g.X < W - 1) & (g.Y >= 2) & (g.Y < 5) & (g.Z == int(cz)))
    if variant == "C":
        m &= g.X < W - 3
        m |= (g.X >= W - 3) & (g.X < W - 1) & (g.Y < 3) & (dy + dz <= 3.5) & (g.Z > 1)
    g.fill(m, "bark")
    grain = (g.Y * 2 + g.Z) % 4 == 0
    g.paint(m & grain & (noise.hash3(g.X // 3, g.Y, g.Z, g.seed) < 0.85), "bark.shade")
    g.paint(m & ((g.Y * 2 + g.Z + 2) % 4 == 0) & (noise.hash3(g.X // 2, g.Y, g.Z, g.seed + 5) < 0.3), "wood")
    # end grain at -X: pale ring with a darker core
    e = m & (g.X <= 1)
    g.paint(e, "wood.light")
    g.paint(e & (dy <= 2) & (dz <= 2) & (dy + dz <= 3.5), "wood")
    g.paint(e & (dy <= 1) & (dz <= 1), "wood.light")
    if variant != "B":
        e2 = m & (g.X >= W - 2) & (g.X < W)
        g.paint(e2, "wood.light")
        g.paint(e2 & (dy <= 2) & (dz <= 2) & (dy + dz <= 3.5), "wood")
    top = g.exposed_top() & m
    g.paint(top, "bark")
    # branch stub on top and a smaller one on the side
    sx = int(W * (0.62 if variant != "C" else 0.4))
    g.box(sx, H, int(cz - 1), sx + 2, H + 1 if H + 1 <= g.H else H, int(cz + 1), "bark")
    if variant in ("A", "C"):
        from _helpers_nature import moss_cap
        moss_cap(g, m & (g.X > 3) & (g.X < W - 4), "grass", "grass.light", depth=1, seed=2, scale=3.0, threshold=0.45, drip=1)


def stump(g, variant):
    W, H, D = g.shape
    cx, cz = W / 2, D / 2
    m = trunk(g, cx, cz, 0, H - 2, 6 if W >= 16 else 3, "bark", "bark.shade", flare=2, flare_h=3, streak=3)
    top = octa(g, cx, cz, H - 2, H - 1, 6.4, None, cut=3)
    g.fill(top, "wood.light")
    # growth rings: octagon outlines
    for rr, role in ((5.0, "wood"), (3.2, "wood.light"), (1.4, "wood")):
        ring = octa(g, cx, cz, H - 2, H - 1, rr, None, cut=max(1, int(rr * 0.5))) & ~octa(g, cx, cz, H - 2, H - 1, rr - 1, None, cut=max(1, int((rr - 1) * 0.5)))
        g.fill(ring & g.is_("wood.light"), role) if False else g.paint(ring, role)
    g.paint(octa(g, cx, cz, H - 2, H - 1, 0.9, None, cut=0), "wood")
    if variant in ("B", "C"):  # a mossy side and a small sprout
        from _helpers_nature import moss_cap
        mm = octa(g, cx, cz, 0, H - 2, 6.4, None, cut=3)
        moss_cap(g, mm, "grass", "grass.light", depth=1, seed=3, scale=2.5, threshold=0.55, drip=1)
    if variant == "C":
        g.box(int(cx) + 2, H - 1, int(cz) - 4, int(cx) + 4, H + 1, int(cz) - 2, "leaf")
        g.box(int(cx) + 2, H + 1, int(cz) - 4, int(cx) + 3, H + 2, int(cz) - 3, "leaf.light")


def hay(g, variant):
    W, H, D = g.shape
    if variant == "A":
        m = rbox(g, 0, 0, 0, W, H, D, "path", corner=1, top=0)
        axis = "x"
    elif variant == "B":
        m = rbox(g, 2, 0, 1, W - 2, H, D - 1, "path", corner=1)
        axis = "x"
    else:
        dy, dz = np.abs(g.Y + 0.5 - H / 2), np.abs(g.Z + 0.5 - D / 2)
        m = ((dy / (H / 2)) ** 2.6 + (dz / (D / 2)) ** 2.6 <= 1.0)
        g.fill(m, "path")
        axis = "x"
    n = noise.hash3(g.X, g.Y, g.Z // 2, g.seed + 1)
    g.paint(m & (n < 0.22), "path.shade")
    g.paint(m & (n > 0.82), "path.light")
    g.paint(g.exposed_top() & m, "path.light")
    for bx in ((3, W - 5) if variant != "C" else (3, W - 5)):
        g.paint(m & (g.X >= bx) & (g.X < bx + 1), "bark")
    if variant == "C":
        g.paint(m & (g.X == 0), "path.shade")
        g.paint(m & (g.X == W - 1), "path.shade")


# ---- cluster ----------------------------------------------------------------------------------------------------
CLUSTER = {
    "A": [("daisy", 6, 7, 14, ("flower_b", "leaf_alt")), ("tulip", 14, 6, 10, ("flower_a", "flower_a.light")), ("daisy", 19, 15, 18, ("trim", "flower_a")),
          ("tulip", 8, 16, 8, ("leaf_alt", "leaf_alt.light")), ("daisy", 13, 19, 12, ("flower_b", "leaf_alt"))],
    "B": [("spike", 7, 8, 24, ("flower_b", "flower_b.light")), ("bell", 11, 14, 14, ("flower_a",)), ("spike", 17, 7, 18, ("flower_a", "flower_a.light")),
          ("bell", 4, 17, 12, ("leaf_alt",)), ("tulip", 16, 17, 8, ("roof", "roof.light"))],
    "C": [("tulip", 5, 6, 9, ("flower_a", "flower_a.light")), ("daisy", 11, 5, 13, ("trim", "flower_a")), ("spike", 17, 9, 20, ("roof.light", "trim")),
          ("daisy", 6, 12, 8, ("leaf_alt", "bark")), ("bell", 9, 17, 12, ("flower_b",)), ("tulip", 17, 17, 12, ("leaf_alt", "leaf_alt.light")),
          ("daisy", 14, 13, 16, ("flower_b", "leaf_alt"))],
}


def cluster(g, variant):
    leaf_mat(g, [(x, z) for _, x, z, *_ in CLUSTER[variant]])
    fn = dict(daisy=daisy, tulip=tulip, spike=spike, bell=bell)
    for kind, x, z, h, cols in CLUSTER[variant]:
        fn[kind](g, x, z, h, *cols)
