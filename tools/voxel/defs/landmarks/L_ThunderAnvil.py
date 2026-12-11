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

from _lmkit import (LGrid, blob, box, tube, prism, top_cells, under_cells, surface, hashmask, noise2, shift, _noise3)

META = {
    "name": "L_ThunderAnvil",
    "island": "Storm",
    "palette": "storm",
    "height": 240,
    "spec": "world_spec 2.5 and 6.3: 240 tall, cloud anvil 120 wide (120 x 80), T tier, at most 30,000 tris in at "
            "most 8 meshes",
    "placement": {"island": "Storm", "islandLocal": [320, 125, 192], "yaw": 0,
                  "note": "centre of cell (2,1), the north half of the stage 80 summit, at the summit floor. The "
                          "anvil overhangs the centre cell (the south half of the summit plaza)."},
}

LO, HI = (-66, -4, -50), (66, 246, 70)


def build(ctx):
    g = LGrid(LO, HI, 1.0, seed=ctx.seed)

    # ---- plinth: stepped slate, with ledges and a forge alcove facing south ---------------------------------------
    g.piece("Plinth")
    for y0, y1, r0, r1, rot in ((-3, 6, 24, 23, 22.5), (6, 16, 21, 20, 0), (16, 28, 18.5, 17, 22.5), (28, 38, 15, 13.5, 0)):
        prism(g, 0, 0, y0, y1, r0, r1, "rock", sides=8, rot=rot, q=1)
    # boulders round the foot
    for k, (ang, rr, s_) in enumerate(((20, 24, 5), (65, 23, 4), (150, 24, 6), (200, 23, 4.5), (250, 22, 5),
                                       (305, 24, 4))):
        a = math.radians(ang)
        blob(g, (math.cos(a) * rr, s_ * 0.6, math.sin(a) * rr), (s_, s_ * 0.8, s_), "rock", q=1, p=2.4)
    # forge alcove: an arched niche in the south face
    g.piece(None)
    alc = box(g, (-6, 0, 12), (6, 12, 30), None, mask_only=True) | box(g, (-4, 12, 12), (4, 14, 30), None, mask_only=True)
    g.fill(alc, None)
    g.piece("Plinth")
    box(g, (-6, -1, 12), (6, 0, 24), "stone")
    # lightning rods on the plinth top: three, the tallest takes the bolt
    rods = [((9, 38, 7), 30), ((-8, 38, 6), 20), ((2, 38, -9), 16)]
    for (rx, ry, rz), h in rods:
        box(g, (rx - 1, ry, rz - 1), (rx + 1, ry + 2, rz + 1), "metal")
        box(g, (rx - 0.5, ry + 2, rz - 0.5), (rx + 0.5, ry + h, rz + 0.5), "metal")
        box(g, (rx - 1, ry + h, rz - 1), (rx + 1, ry + h + 2, rz + 1), "accent")
        for yy in range(int(ry) + 6, int(ry + h), 6):
            box(g, (rx - 1.5, yy, rz - 0.5), (rx + 1.5, yy + 1, rz + 0.5), "metal")

    # ---- cloud column: a knobbly stack of billows widening upward, 34 to 150 --------------------------------------
    g.piece("Stalk")
    billows = []
    for i in range(8):
        y = 44 + i * 14.0
        a = i * 2.3
        off = 2.5 + i * 0.6
        rad = 15.5 + i * 1.6 + 2.0 * math.sin(i * 1.7)
        billows.append(((math.cos(a) * off, y, math.sin(a) * off * 0.8 + i * 0.5), (rad, rad * 0.78, rad * 0.95)))
        b_ = a + 2.6
        billows.append(((math.cos(b_) * (off + rad * 0.65), y + 6, math.sin(b_) * (off + rad * 0.65)),
                        (rad * 0.6, rad * 0.55, rad * 0.6)))
    for k, (c, r) in enumerate(billows):
        blob(g, c, r, "trim", q=2, p=2.1, wobble=0.05, wscale=12, seed=k * 17)

    # ---- the head: a cauliflower that widens toward the anvil, 140 to 214 (narrower than the anvil) ------------------
    g.piece("Billows")
    head = [((0, 160, 6), (27, 22, 24)), ((16, 174, 12), (22, 18, 20)), ((-17, 176, 8), (22, 18, 20)),
            ((3, 192, 14), (28, 18, 26)), ((24, 198, 18), (18, 14, 17)), ((-24, 200, 16), (19, 14, 17)),
            ((5, 202, -4), (26, 16, 21)), ((-10, 152, -5), (17, 14, 15)), ((14, 150, -3), (15, 12, 14))]
    for k, (c, r) in enumerate(head):
        blob(g, c, r, "trim", q=2, p=2.15, wobble=0.06, wscale=12, seed=100 + k)

    # ---- the anvil: flat top 120 x 84, overhanging south, lumpy edge, mammatus underneath ----------------------------
    g.piece("Anvil")
    ac = (0.0, 220.0, 12.0)
    sl, x, y, z = g.window((-66, 198, -50), (66, 246, 70))
    X, Y, Z = np.floor(x / 2) * 2 + 1, np.floor(y / 2) * 2 + 1, np.floor(z / 2) * 2 + 1
    edge = _noise3(X, 0 * Y, Z, 14.0, g.seed + 7)
    rx, rz = 60.0 * (0.92 + 0.12 * edge), 41.0 * (0.92 + 0.12 * edge)
    d = (np.abs(X - ac[0]) / rx) ** 2.6 + (np.abs(Z - ac[2]) / rz) ** 2.6
    # thickness: thick (24) over the head, thinning to 8 at the rim; flat top at 236 with a slight dome
    top = 236 + 3 * (1 - np.clip(d, 0, 1))
    bot = 226 - 14 * (1 - np.clip(d, 0, 1)) ** 1.5
    an = (d <= 1.0) & (Y < top) & (Y >= bot)
    m = np.zeros(g.shape, bool)
    m[sl] = an
    g.fill(m, "trim")
    # roll the rim: a lip one step proud just under the top edge
    lip = (d > 0.84) & (d <= 1.06) & (Y >= 230) & (Y < 236)
    m2 = np.zeros(g.shape, bool)
    m2[sl] = lip
    g.fill(m2 & ~g.solid, "trim")
    # mammatus: rounded pouches under the overhang (south and the ends), not over the head
    rng = np.random.default_rng(ctx.seed + 3)
    pouches = 0
    for _ in range(400):
        px, pz = rng.uniform(-56, 56), rng.uniform(-36, 52)
        dd = (abs(px) / 58) ** 2.6 + (abs(pz - ac[2]) / 40) ** 2.6
        if dd > 0.85 or (abs(px) < 30 and pz < 30):
            continue
        under_y = 226 - 14 * (1 - dd) ** 1.5
        r = rng.uniform(4, 7)
        blob(g, (px, under_y - r * 0.4, pz), (r, r * 0.8, r), "trim", q=2, p=2.0)
        pouches += 1
        if pouches >= 22:
            break

    # ---- the bolt: zig-zag from the anvil's underside to the tallest rod (one Neon part, small faces) ---------------
    g.piece("Bolt")
    tip = (9, 38 + 30 + 2, 7)
    path = [(46, 222, 40), (30, 190, 32), (50, 158, 38), (30, 124, 28), (44, 98, 30), (22, 80, 16), tip]
    _bolt(g, path, 2)
    _bolt(g, [(30, 190, 32), (18, 176, 36), (22, 166, 42)], 1)    # forks
    _bolt(g, [(30, 124, 28), (40, 112, 18), (36, 104, 12)], 1)

    # ---- paint: clean cloud light: bright tops, light sides, one soft grey band underneath; storm-dark only under
    # the anvil and in the mammatus (a noisy mottle read as rock in the first pass)
    g.piece(None)
    cloud = g.is_("trim")
    yy = g.ys[None, :, None]
    g.paint(cloud & (noise2(g, 22, 41) < 0.28) & (yy < 150), "stone.light")
    g.paint(cloud & top_cells(g), "snow")
    g.paint(cloud & under_cells(g, cloud, depth=2) & ~top_cells(g), "stone")
    anvil = g.piece_mask("Anvil")
    g.paint(anvil & under_cells(g, anvil, depth=2), "rock")
    g.paint(anvil & under_cells(g, anvil, depth=1), "rock.shade")
    g.paint(anvil & top_cells(g) & (noise2(g, 18, 9) > 0.7), "trim")
    g.paint(m2 & g.solid & surface(g) & ~top_cells(g) & ~under_cells(g, anvil, depth=2), "snow")
    # plinth: slate courses and mossy storm-grass on the ledges
    slate = g.piece_mask("Plinth") & g.is_("rock")
    g.paint(slate & ((g.Y % 3) == 0), "rock.shade")
    g.paint(slate & ((g.X + g.Z + (g.Y // 3) * 2) % 7 == 0), "stone")
    ledge = top_cells(g) & slate
    g.paint(ledge, "grass")
    g.paint(ledge & (noise2(g, 5, 13) > 0.6), "grass.light")
    inner = surface(g) & box(g, (-8, -1, 10), (8, 16, 30), None, mask_only=True) & g.is_any("rock", "rock.shade", "stone")
    g.paint(inner, "rock.shade")

    return {"mass": g, "detail": [build_detail(ctx)], "collision": COLLISION, "walkable": WALKABLE,
            "preview": PREVIEW, "far": {"block": 10, "threshold": 0.3, "min_y": 0}}


def _bolt(g, path, w):
    """Staircase bolt: a w x w section stepping one stud in y at a time, so no Neon face is bigger than w x 4."""
    for (x0, y0, z0), (x1, y1, z1) in zip(path[:-1], path[1:]):
        n = int(abs(y1 - y0))
        for i in range(n + 1):
            t = i / max(1, n)
            x, y, z = round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), round(z0 + (z1 - z0) * t)
            box(g, (x - w / 2, y, z - w / 2), (x + w / 2, y + 1, z + w / 2), "glow")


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
    box(d, (-5.5, 14, 26.5), (5.5, 14.5, 27.5), "accent")
    # slate steps down to the plaza
    box(d, (-6, -1, 24), (6, 0, 28), "rock")
    box(d, (-5, -1, 28), (5, -0.5, 30), "rock")
    d.paint(d.is_("rock") & (((d.X // 3) + (d.Z // 3)) % 2 == 0), "rock.shade")
    # storm flowers either side
    for fx, fz, role in ((-9, 27, "accent"), (-10.5, 29, "flower_b"), (9.5, 27.5, "accent"), (10.5, 29.5, "flower_b"),
                         (-8, 30, "flower_b"), (8, 30.5, "accent")):
        box(d, (fx - 0.25, 0, fz - 0.25), (fx + 0.25, 1.0, fz + 0.25), "grass.shade")
        box(d, (fx - 0.75, 1.0, fz - 0.75), (fx + 0.75, 1.5, fz + 0.75), role)
    return d


COLLISION = [
    {"name": "PlinthLow", "shape": "Cylinder", "centre": [0, 7, -4], "size": [16, 42, 42], "rotation": [0, 0, 90],
     "note": "set back 4 studs so the forge alcove (x -6..6, z 12..24) stays open"},
    {"name": "PlinthAlcoveW", "shape": "Block", "centre": [-13, 7, 17], "size": [14, 14, 10]},
    {"name": "PlinthAlcoveE", "shape": "Block", "centre": [13, 7, 17], "size": [14, 14, 10]},
    {"name": "PlinthHigh", "shape": "Cylinder", "centre": [0, 26, 0], "size": [24, 36, 36], "rotation": [0, 0, 90]},
    {"name": "Stalk", "shape": "Cylinder", "centre": [0, 95, 2], "size": [110, 32, 32], "rotation": [0, 0, 90],
     "note": "only so paint and thrown things stop; nobody reaches it"},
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
