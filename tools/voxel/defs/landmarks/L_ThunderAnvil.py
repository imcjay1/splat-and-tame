"""Thunder Anvil: Thunderhead's landmark, 240 studs tall with a cloud anvil 120 wide, on the summit (stage 80).

A cumulonimbus built like a monument: a stepped slate plinth with a forge alcove and lightning rods, a twisting
column of storm billows, a cauliflower head, and the flat anvil top spreading 120 x 84 studs, leaning south over the
summit plaza (so the plaza really is "under the Thunder Anvil"), with mammatus pouches hanging from its underside. A
fixed zig-zag bolt (one Neon part, small faces only) strikes from the anvil to the tallest lightning rod. Cloud tops
are bright, undersides storm-dark, so it reads against Thunderhead's dark sky. 0.5-stud detail at the forge alcove.

Anchor: plinth centre at the summit floor (stage 80, island-local y 125). Yaw 0: the anvil's long axis runs east to
west (X) and it overhangs +Z (south) by about 40 studs; the forge alcove faces +Z.
"""
from __future__ import annotations

import math

import numpy as np

from _lmkit import (coll_box, coll_cylinder, LGrid, blob, box, tube, prism, top_cells, under_cells, surface, hashmask, noise2, shift, _noise3)

META = {
    "name": "L_ThunderAnvil",
    "island": "Storm",
    "palettes": ["storm_e", "storm_a"],   # E (Thunder Anvil area) first; A (Squall) as an alternate skin
    # the bolt is painted with the storm accent (#FFE14D in every storm palette) and must glow: Neon for this
    # landmark only; every other yellow on it uses `cloth`, which is the same yellow but stays SmoothPlastic
    "materials": {"accent": {"material": "Neon"}},
    "height": 240,
    "spec": "world_spec 2.5 and 6.3: 240 tall, cloud anvil 120 wide (120 x 80), T tier, at most 30,000 tris in at "
            "most 8 meshes",
    "placement": {"island": "Storm", "islandLocal": [320, 125, 192], "yaw": 0,
                  "note": "centre of cell (2,1), the north half of the stage 80 summit, at the summit floor. The "
                          "anvil overhangs the centre cell (the south half of the summit plaza)."},
}

LO, HI = (-100, -4, -52), (72, 268, 70)
ANVIL_CX, ANVIL_CZ = 8.0, 12.0     # the slab is centred east of the column so the horn can reach out west


def build(ctx):
    g = LGrid(LO, HI, 1.0, seed=ctx.seed)
    rng = np.random.default_rng(ctx.seed + 11)

    # ---- plinth: stepped slate, with ledges and a forge alcove facing south ---------------------------------------
    g.piece("Plinth")
    for y0, y1, r0, r1, rot in ((-3, 6, 24, 23, 22.5), (6, 16, 21, 20, 0), (16, 28, 18.5, 17, 22.5), (28, 38, 15, 13.5, 0)):
        prism(g, 0, 0, y0, y1, r0, r1, "rock", sides=8, rot=rot, q=1)
    for k, (ang, rr, s_) in enumerate(((20, 24, 5), (65, 23, 4), (150, 24, 6), (200, 23, 4.5), (250, 22, 5),
                                       (305, 24, 4))):
        a = math.radians(ang)
        blob(g, (math.cos(a) * rr, s_ * 0.6, math.sin(a) * rr), (s_, s_ * 0.8, s_), "rock", q=1, p=2.4)
    g.piece(None)
    alc = box(g, (-6, 0, 12), (6, 12, 30), None, mask_only=True) | box(g, (-4, 12, 12), (4, 14, 30), None, mask_only=True)
    g.fill(alc, None)
    g.piece("Plinth")
    box(g, (-6, -1, 12), (6, 0, 24), "stone")
    rods = [((9, 38, 7), 30), ((-8, 38, 6), 20), ((2, 38, -9), 16)]
    for (rx, ry, rz), h in rods:
        box(g, (rx - 1, ry, rz - 1), (rx + 1, ry + 2, rz + 1), "metal")
        box(g, (rx - 0.5, ry + 2, rz - 0.5), (rx + 0.5, ry + h, rz + 0.5), "metal")
        box(g, (rx - 1, ry + h, rz - 1), (rx + 1, ry + h + 2, rz + 1), "cloth")
        for yy in range(int(ry) + 6, int(ry + h), 6):
            box(g, (rx - 1.5, yy, rz - 0.5), (rx + 1.5, yy + 1, rz + 0.5), "metal")

    # ---- cloud column (v2: irregular): billows of random size, spacing, offset and squash, a lean to the south-
    # east, and side puffs at random angles, so the stack no longer reads as stacked tyres ------------------------------
    g.piece("Stalk")
    y = 42.0
    i = 0
    while y < 146:
        t = (y - 42) / 104
        rad = 14.5 + 9 * t + rng.uniform(-2.5, 3.0)
        lean = (4 + 6 * t, 2 + 5 * t)
        ox, oz = lean[0] + rng.uniform(-4, 4), lean[1] + rng.uniform(-4, 4)
        blob(g, (ox, y, oz), (rad * rng.uniform(0.9, 1.1), rad * rng.uniform(0.6, 0.85), rad * rng.uniform(0.85, 1.05)),
             "cloud", q=2, p=2.1, wobble=0.07, wscale=11, seed=i * 17)
        for _ in range(int(rng.integers(1, 3))):
            a = rng.uniform(0, 2 * math.pi)
            sr = rad * rng.uniform(0.4, 0.65)
            blob(g, (ox + math.cos(a) * rad * 0.75, y + rng.uniform(-3, 7), oz + math.sin(a) * rad * 0.75),
                 (sr, sr * rng.uniform(0.7, 0.95), sr), "cloud", q=2, p=2.1, wobble=0.06, wscale=9, seed=i * 31 + 7)
        y += rng.uniform(9, 17)
        i += 1

    # ---- the head: a cauliflower widening into the anvil, 140 to 214 -----------------------------------------------
    g.piece("Billows")
    head = [((8, 160, 10), (27, 22, 24)), ((24, 174, 14), (22, 18, 20)), ((-12, 176, 10), (22, 18, 20)),
            ((10, 192, 16), (28, 18, 26)), ((32, 198, 20), (18, 14, 17)), ((-18, 200, 16), (19, 14, 17)),
            ((12, 202, -2), (26, 16, 21)), ((-4, 152, -3), (17, 14, 15)), ((22, 150, -1), (15, 12, 14))]
    for k, (c, r) in enumerate(head):
        jit = rng.uniform(-3, 3, 3)
        blob(g, (c[0] + jit[0], c[1] + jit[1], c[2] + jit[2]), (r[0] * rng.uniform(0.85, 1.1), r[1], r[2]),
             "cloud", q=2, p=2.15, wobble=0.07, wscale=12, seed=100 + k)

    # ---- the anvil (v2: a real anvil outline): a flat top 100 x 82, a square heel on the east and a tapering
    # horn reaching 38 studs out on the west, mammatus underneath --------------------------------------------------
    g.piece("Anvil")
    sl, x, y_, z = g.window((-100, 198, -52), (72, 252, 70))
    X, Y, Z = np.floor(x / 2) * 2 + 1, np.floor(y_ / 2) * 2 + 1, np.floor(z / 2) * 2 + 1
    edge = _noise3(X, 0 * Y, Z, 14.0, g.seed + 7)
    rx, rz = 50.0 * (0.94 + 0.10 * edge), 41.0 * (0.92 + 0.12 * edge)
    dx = X - ANVIL_CX
    # the east half is squarer (the heel), the west half rounder where the horn grows out
    pwr = np.where(dx > 0, 4.0, 2.4)
    d = (np.abs(dx) / rx) ** pwr + (np.abs(Z - ANVIL_CZ) / rz) ** pwr
    top = 238 + 4 * (1 - np.clip(d, 0, 1))
    bot = 224 - 14 * (1 - np.clip(d, 0, 1)) ** 1.5
    slab = (d <= 1.0) & (Y < top) & (Y >= bot)
    m = np.zeros(g.shape, bool)
    m[sl] = slab
    g.fill(m, "cloud")
    lip = (d > 0.84) & (d <= 1.06) & (Y >= 230) & (Y < 236)
    m2 = np.zeros(g.shape, bool)
    m2[sl] = lip
    g.fill(m2 & ~g.solid, "cloud")
    # the horn: a flattened cone from the slab's west edge, curling slightly up at the tip
    horn = tube(g, [(-36, 231, 12), (-58, 232, 12), (-76, 234, 12), (-90, 238, 12)], [13.0, 9.0, 5.5, 2.5], None,
                q=2, squash=0.72, mask_only=True)
    g.fill(horn & ~g.solid, "cloud")
    g.fill(horn & (g.ys[None, :, None] >= 233) & ~g.solid, "cloud")
    pouches = 0
    for _ in range(500):
        px, pz = rng.uniform(-40, 56), rng.uniform(-36, 52)
        dd = (abs(px - ANVIL_CX) / 48) ** 2.6 + (abs(pz - ANVIL_CZ) / 40) ** 2.6
        if dd > 0.85 or (abs(px - 8) < 30 and pz < 30):
            continue
        under_y = 226 - 14 * (1 - dd) ** 1.5
        r = rng.uniform(4, 7)
        blob(g, (px, under_y - r * 0.4, pz), (r, r * 0.8, r), "cloud", q=2, p=2.0)
        pouches += 1
        if pouches >= 20:
            break
    # rods jutting out of the anvil top and heel: thick (3 x 3) so they survive the far version, yellow-tipped
    g.piece("Anvil")
    for base, direction, length in (((40, 238, 10), (0.55, 1, 0.1), 30), ((14, 238, -14), (0.1, 1, -0.45), 24),
                                    ((-10, 238, 30), (-0.2, 1, 0.45), 20), ((52, 232, 34), (0.8, 0.6, 0.4), 18)):
        dvec = np.array(direction, float)
        dvec /= np.linalg.norm(dvec)
        b0 = np.array(base, float)
        tip_ = b0 + dvec * length
        tube(g, [tuple(b0), tuple(tip_)], [1.6, 1.4], "metal", q=1, p=4.0)
        blob(g, tuple(tip_ + dvec * 1.5), (2.2, 2.2, 2.2), "cloth", q=1, p=2.6)

    # ---- the bolt: yellow Neon (storm accent, a material override for this landmark only) ----------------------------
    g.piece("Bolt")
    tip = (9, 38 + 30 + 2, 7)
    path = [(46, 222, 40), (30, 190, 32), (50, 158, 38), (30, 124, 28), (44, 98, 30), (22, 80, 16), tip]
    _bolt(g, path, 2)
    _bolt(g, [(30, 190, 32), (18, 176, 36), (22, 166, 42)], 1)
    _bolt(g, [(30, 124, 28), (40, 112, 18), (36, 104, 12)], 1)
    # where the bolt passes through cloud, the cloud gives way (the bolt must show its whole length)
    g.piece(None)

    # ---- paint: cloud roles (v3 palettes): bright tops, light sides, grey band underneath, dark undersides ---------
    cloud = g.is_("cloud")
    yy = g.ys[None, :, None]
    g.paint(cloud & (noise2(g, 22, 41) < 0.3) & (yy < 150), "cloud_grey.light")
    g.paint(cloud & top_cells(g), "cloud.light")
    g.paint(cloud & top_cells(g) & (noise2(g, 8, 5) < 0.3), "cloud")
    g.paint(cloud & under_cells(g, cloud, depth=2) & ~top_cells(g), "cloud_grey")
    anvil = g.piece_mask("Anvil") & g.is_any("cloud", "cloud.light", "cloud_grey", "cloud_grey.light")
    g.paint(anvil & under_cells(g, anvil, depth=2), "cloud_dark")
    g.paint(anvil & under_cells(g, anvil, depth=1), "cloud_dark.shade")
    g.paint(anvil & top_cells(g) & (noise2(g, 18, 9) > 0.7), "cloud")
    g.paint(m2 & g.solid & surface(g) & ~top_cells(g) & ~under_cells(g, anvil, depth=2), "cloud.light")
    # plinth: slate courses and storm-grass on the ledges
    slate = g.piece_mask("Plinth") & g.is_("rock")
    g.paint(slate & ((g.Y % 3) == 0), "rock.shade")
    g.paint(slate & ((g.X + g.Z + (g.Y // 3) * 2) % 7 == 0), "stone")
    ledge = top_cells(g) & slate
    g.paint(ledge, "grass")
    g.paint(ledge & (noise2(g, 5, 13) > 0.6), "grass.light")
    inner = surface(g) & box(g, (-8, -1, 10), (8, 16, 30), None, mask_only=True) & g.is_any("rock", "rock.shade", "stone")
    g.paint(inner, "rock.shade")

    return {"mass": g, "detail": [build_detail(ctx)], "collision": COLLISION, "walkable": WALKABLE,
            "preview": PREVIEW, "far": {"block": 8, "threshold": 0.3, "min_y": 0, "skip": ("glow", "accent")}}


def _bolt(g, path, w):
    """Staircase bolt: a w x w section stepping one stud in y at a time, so no Neon face is bigger than w x 4."""
    for (x0, y0, z0), (x1, y1, z1) in zip(path[:-1], path[1:]):
        n = int(abs(y1 - y0))
        for i in range(n + 1):
            t = i / max(1, n)
            x, y, z = round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), round(z0 + (z1 - z0) * t)
            box(g, (x - w / 2, y, z - w / 2), (x + w / 2, y + 1, z + w / 2), "accent")


def build_detail(ctx):
    """0.5-stud dressing at the forge alcove: an anvil on a block, a glowing teal forge vent, chains, a sign plate,
    slate steps."""
    d = LGrid((-14, -1, 8), (14, 18, 32), 0.5, seed=ctx.seed + 100)
    d.piece("Forge")
    # the little anvil (the pun, at player scale) on a stone block inside the alcove
    box(d, (-2.5, 0, 15), (2.5, 2.5, 18), "stone")
    box(d, (-3.5, 2.5, 15.5), (3.5, 3.5, 17.5), "metal")
    box(d, (-2, 3.5, 15.75), (2, 4.5, 17.25), "metal")
    box(d, (-4.5, 4.5, 15.5), (3.5, 6, 17.5), "metal")
    box(d, (3.5, 5, 16), (5.5, 6, 17), "metal")       # the horn
    d.paint(d.is_("metal") & top_cells(d), "trim")
    # forge vent at the back of the alcove: a grate with a teal glow behind it
    box(d, (-4, 1, 12.5), (4, 7, 13.5), "glow")
    for x in np.arange(-4, 4.5, 1.5):
        box(d, (x - 0.25, 1, 13.5), (x + 0.25, 7, 14), "metal")
    box(d, (-4.5, 7, 13), (4.5, 7.5, 14.5), "metal")
    box(d, (-4.5, 0.5, 13), (4.5, 1, 14.5), "metal")
    # chains hanging at the alcove mouth
    for s in (-1, 1):
        for yy in np.arange(8, 13.5, 1.0):
            off = 0.25 if (yy * 2) % 2 == 0 else 0
            box(d, (s * 5 - 0.25 + off, yy, 26), (s * 5 + 0.25 + off, yy + 0.75, 26.5), "metal")
    # sign plate above the alcove
    box(d, (-5, 14.5, 26.5), (5, 17.5, 27.5), "trim")
    box(d, (-5.5, 14, 26.5), (5.5, 14.5, 27.5), "cloth")
    # slate steps down to the plaza
    box(d, (-6, -1, 24), (6, 0, 28), "rock")
    box(d, (-5, -1, 28), (5, -0.5, 30), "rock")
    d.paint(d.is_("rock") & (((d.X // 3) + (d.Z // 3)) % 2 == 0), "rock.shade")
    # storm flowers either side
    for fx, fz, role in ((-9, 27, "cloth"), (-10.5, 29, "flower_b"), (9.5, 27.5, "cloth"), (10.5, 29.5, "flower_b"),
                         (-8, 30, "flower_b"), (8, 30.5, "cloth")):
        box(d, (fx - 0.25, 0, fz - 0.25), (fx + 0.25, 1.0, fz + 0.25), "grass.shade")
        box(d, (fx - 0.75, 1.0, fz - 0.75), (fx + 0.75, 1.5, fz + 0.75), role)
    return d


COLLISION = [
    coll_cylinder("PlinthLow", (0, 0, -4), 14, 21, note="set back 4 studs so the forge alcove (x -6..6, z 12..24) stays open"),
    coll_box("PlinthAlcoveW", (-20, 0, 12), (-6, 14, 22)),
    coll_box("PlinthAlcoveE", (6, 0, 12), (20, 14, 22)),
    coll_cylinder("PlinthHigh", (0, 14, 0), 24, 18),
    coll_cylinder("Stalk", (6, 38, 6), 112, 17, note="only so paint and thrown things stop; nobody reaches it"),
]

WALKABLE = [
    "Forge alcove: a niche 12 wide, 12 to 14 tall and 12 deep in the plinth's south face, slate floor at y 0; the "
    "small anvil and grate are decoration (no collider). Chest spot.",
    "The plinth ledges (y 6, 16, 28) are steps of 10 to 12 studs: not walkable, deliberately (no climbing the rods).",
    "The anvil overhangs the plaza 160 to 240 studs up; nothing up there is reachable.",
    "Bolt: Neon, no collision, CanQuery false. It is static; Ambient can flicker its Transparency for strikes.",
]

PREVIEW = {
    "ground": [(-200, -180, 200, 220, 0, "grass.shade")],
    "close": {"eye": [22, 7, 78], "target": [0, 34, 0]},
    "mid": {"eye": [230, 140, 320], "target": [0, 115, 0]},
    "far": {"eye": [-150, 80, 1000], "target": [0, 115, 0]},
    "hero": {"eye": [150, 120, 230], "target": [0, 110, 0]},
    "sky": ((0x4A, 0x58, 0x70), (0x8A, 0x9A, 0xB4)),
    "haze": (0x8A, 0x9A, 0xB4),
    "player": [4, 0, 40],
}
