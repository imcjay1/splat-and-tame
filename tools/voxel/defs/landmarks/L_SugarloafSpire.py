"""Sugarloaf Spire: Sugar Shelf's landmark, 220 studs tall, on the summit (stage 40, Sugarloaf Crown).

A giant piped meringue / soft-serve: a six-lobed star section twisting two and a quarter turns as it tapers, in four
soft tiers, with pink and cream lobes so the twist reads from across the map, sprinkles on every step, jelly lights on
the crests, a curled tip and a cherry on top. It stands on a wafer rotunda with four arches, so the summit really
is "under the spire": players walk in under a candy-cane-pillared drum and look up at the swirl. The four corner
pillars are candy canes whose hooks turn outward. Detail at 0.5 studs round the south arch: gumdrop trim, two
lollipops, jelly lamps, a sign plate.

Anchor: drum centre at the summit floor (stage 40, island-local y 125). Yaw 0: arches face the four axes; the
east arch lines up with the stage 39 -> 40 gate (16 wide) when placed at the centre of cell (2,1).
"""
from __future__ import annotations

import math

import numpy as np

from _lmkit import (coll_box, coll_cylinder, LGrid, blob, box, tube, prism, top_cells, under_cells, surface, hashmask, noise2, shift,
                    _noise3)

META = {
    "name": "L_SugarloafSpire",
    "island": "Candy",
    "palettes": ["candy_a", "candy_e"],   # A (raspberry icing, the approved v1 look) first; E (Sugarloaf plum) alternate
    "height": 220,
    "spec": "world_spec 2.5 and 6.3: 220 tall, 56 x 56, T tier, at most 30,000 tris in at most 8 meshes",
    "placement": {"island": "Candy", "islandLocal": [320, 125, 192], "yaw": 0,
                  "note": "centre of cell (2,1), the north half of the stage 40 summit, at the summit floor. "
                          "Arches face N, E, S and W; the east arch faces the stage 39 -> 40 gate."},
}

LO, HI = (-40, -8, -40), (40, 228, 40)
DRUM_R = 27.0      # drum apothem
DRUM_TOP = 30.0   # v2: taller drum, so the sign plate sits clear of the icing rim
ARCH_W, ARCH_H = 16.0, 17.0
INNER_R = 17.0
LOBES, TWIST, TIERS = 6, 2.25 * 2 * math.pi, 4
SPLIT_Y = 96.0


def build(ctx):
    g = LGrid(LO, HI, 1.0, seed=ctx.seed)

    # ---- wafer drum with four arches -------------------------------------------------------------------------------
    g.piece("Drum")
    prism(g, 0, 0, -2, 2, DRUM_R + 2, DRUM_R + 2, "soil", sides=8, rot=22.5, q=1)           # biscuit plinth
    prism(g, 0, 0, 2, DRUM_TOP, DRUM_R, DRUM_R, "soil", sides=8, rot=22.5, q=1)
    prism(g, 0, 0, DRUM_TOP, DRUM_TOP + 3, DRUM_R + 1.5, DRUM_R + 1.5, "grass", sides=8, rot=22.5, q=1)  # icing rim
    hollow = prism(g, 0, 0, 0, DRUM_TOP - 4, INNER_R, INNER_R, None, sides=8, rot=22.5, q=1, mask_only=True)
    for a in range(4):
        ax, az = [(1, 0), (0, 1), (-1, 0), (0, -1)][a]
        if ax:
            arch = box(g, (min(0, ax * 40), 0, -ARCH_W / 2), (max(0, ax * 40), ARCH_H, ARCH_W / 2), None, mask_only=True)
            arch |= box(g, (min(0, ax * 40), ARCH_H, -ARCH_W / 2 + 2), (max(0, ax * 40), ARCH_H + 2, ARCH_W / 2 - 2), None, mask_only=True)
            arch |= box(g, (min(0, ax * 40), ARCH_H + 2, -ARCH_W / 2 + 5), (max(0, ax * 40), ARCH_H + 3, ARCH_W / 2 - 5), None, mask_only=True)
        else:
            arch = box(g, (-ARCH_W / 2, 0, min(0, az * 40)), (ARCH_W / 2, ARCH_H, max(0, az * 40)), None, mask_only=True)
            arch |= box(g, (-ARCH_W / 2 + 2, ARCH_H, min(0, az * 40)), (ARCH_W / 2 - 2, ARCH_H + 2, max(0, az * 40)), None, mask_only=True)
            arch |= box(g, (-ARCH_W / 2 + 5, ARCH_H + 2, min(0, az * 40)), (ARCH_W / 2 - 5, ARCH_H + 3, max(0, az * 40)), None, mask_only=True)
        hollow |= arch & (g.Y >= g.origin[1])
    g.fill(hollow, None)
    # inner floor: cream and pink checker tiles
    prism(g, 0, 0, -1, 0, INNER_R, INNER_R, "stone", sides=8, rot=22.5, q=1)
    flr = prism(g, 0, 0, -1, 0, INNER_R, INNER_R, None, sides=8, rot=22.5, q=1, mask_only=True)
    g.paint(flr & (((g.X // 4) + (g.Z // 4)) % 2 == 0), "grass.light")

    # ---- candy-cane corner pillars with outward hooks ------------------------------------------------------------
    g.piece("Canes")
    canes = []
    for k in range(4):
        a = math.radians(45 + 90 * k)
        cx, cz = math.cos(a) * (DRUM_R + 1), math.sin(a) * (DRUM_R + 1)
        ox, oz = math.cos(a), math.sin(a)
        pts = [(cx, -1, cz), (cx, 38, cz), (cx + ox * 3, 44, cz + oz * 3), (cx + ox * 8, 45, cz + oz * 8),
               (cx + ox * 11, 41, cz + oz * 11), (cx + ox * 11, 36, cz + oz * 11)]
        canes.append(tube(g, pts, [4, 4, 4, 4, 4, 3.5], "trim", q=2))

    # ---- the swirl: a piped meringue / soft-serve: a 6-lobed star section, twisted, tapering, in 4 soft tiers ----
    Y0, Y1 = DRUM_TOP + 1.0, 192.0
    sl, x, y, z = g.window((-34, Y0, -34), (34, Y1, 34))
    X, Yq, Z = np.floor(x / 2) * 2 + 1, np.floor((y - Y0) / 2) * 2 + 1 + Y0, np.floor(z / 2) * 2 + 1
    h = np.clip((Yq - Y0) / (Y1 - Y0), 0, 1)
    tier = (h * TIERS) % 1.0                                        # soft tiers: each bulges then tucks in
    R = (21.0 * (1 - h) ** 0.95 + 3.0)   # v2: base radius 21 (was 25): the lowest tier sits inside the icing rim
    R = R * (1.0 + 0.11 * np.sin(np.pi * tier) - 0.05)
    th = np.arctan2(Z, X) - TWIST * h
    lobe = np.cos(LOBES * th)
    body = np.hypot(X, Z) <= R * (0.85 + 0.15 * lobe)
    m = np.zeros(g.shape, bool)
    m[sl] = body
    lobe_full = np.zeros(g.shape)
    lobe_full[sl] = lobe
    hfull = np.zeros(g.shape)
    hfull[sl] = np.broadcast_to(h, body.shape)
    g.piece("SwirlLow")
    g.fill(m & (g.ys[None, :, None] < SPLIT_Y), "grass")
    g.piece("SwirlHigh")
    g.fill(m & (g.ys[None, :, None] >= SPLIT_Y), "grass")
    # the curled tip and the cherry
    tip = [(0, Y1 - 4, 0), (0, Y1 + 3, 0), (2, Y1 + 9, -1), (6, Y1 + 11, -3), (9, Y1 + 9, -5), (10, Y1 + 6, -6)]
    tube(g, tip, [3.5, 3.2, 3.0, 2.6, 2.2, 2.0], "grass", q=2)
    cy = Y1 + 15
    blob(g, (-3, cy, 2), (6, 6, 6), "roof.shade", q=1, p=2.1)
    g.paint(blob(g, (-5, cy + 2, 0), (2, 2, 2), None, q=1, mask_only=True), "roof.light")
    tube(g, [(-3, cy + 5, 2), (-2, cy + 9, 1), (1, cy + 12, -1)], [1.0, 1.0, 0.8], "leaf.shade", q=1)
    blob(g, (2, cy + 12, -2), (2.5, 1.2, 1.5), "leaf", q=1)
    swirl_hi = g.piece_mask("SwirlHigh")

    # ---- paint (recolours keep each voxel's piece) ------------------------------------------------------------------
    g.piece(None)
    yy = g.ys[None, :, None]
    icing = g.is_("grass") & (yy >= Y0)
    # twisted stripes: every other lobe cream, so the twist reads from across the map
    th_full = np.arctan2(g.zs[None, None, :], g.xs[:, None, None]) - TWIST * hfull
    stripe = (np.floor(th_full * LOBES / (2 * np.pi) + 0.5).astype(int) % 2) == 0
    body_ix = icing & (hfull > 0)
    g.paint(body_ix & stripe, "trim")
    g.paint(body_ix & ~stripe & (lobe_full > 0.8), "grass.light")
    g.paint(body_ix & stripe & (lobe_full > 0.8), "trim.light")
    g.paint(body_ix & (lobe_full < -0.55), "grass.shade")
    g.paint(body_ix & (((hfull * TIERS) % 1.0) < 0.03), "grass.shade")    # tier tuck line
    # sprinkles on the step tops: 1 x 1, four colours, sparse
    up = top_cells(g) & g.is_any("grass", "grass.light", "trim.light", "trim")
    for role, seed in (("leaf", 21), ("flower_b", 22), ("leaf_alt", 23), ("accent", 24)):
        g.paint(hashmask(g, up, 0.025, seed), role)
    # candy-cane stripes: diagonal accent bands round each cane
    cane = g.is_("trim") & g.piece_mask("Canes")
    g.paint(cane & (((g.Y + g.X + g.Z) // 3) % 2 == 0), "roof")
    # wafer pattern on the drum: grid grooves every 4 studs, darker plinth, icing drips off the rim
    drum = g.piece_mask("Drum")
    wafer = drum & g.is_("soil")
    g.paint(wafer & ((g.Y % 4 == 1) | ((g.X + g.Z) % 4 == 0)), "soil.shade")
    g.paint(wafer & (yy < 2), "soil.shade")
    rim = drum & g.is_("grass")
    cur = rim & under_cells(g, rim, depth=1)
    dl = noise2(g, 3, 31)
    for i in range(7):
        nxt = shift(cur, dy=-1) & drum & g.solid & ~g.is_("grass")
        nxt &= dl > 0.2 + i * 0.11
        # keep the south face over the arch clear: the sign plate lives there
        nxt &= ~((np.abs(g.xs[:, None, None]) < 8) & (g.zs[None, None, :] > 18))
        g.paint(nxt, "grass")
        cur = nxt
    g.paint(rim & top_cells(g), "grass.light")
    inner = surface(g) & drum & (np.hypot(g.xs[:, None, None], g.zs[None, None, :]) < INNER_R + 3) & g.is_("soil")
    g.paint(inner, "soil.shade")

    # ---- glow: jelly lights on the lobe crests of the upper swirl (one Neon part) ------------------------------------
    g.piece("SwirlHigh")
    cand = np.argwhere(surface(g) & swirl_hi & (yy > 100) & (yy < 182) & (lobe_full > 0.85) & ~top_cells(g))
    r = np.random.default_rng(ctx.seed + 9)
    r.shuffle(cand)
    placed = []
    for i, j, k in cand:
        x, y, z = g.xs[i], g.ys[j], g.zs[k]
        if any(abs(x - a) + abs(y - b) * 0.6 + abs(z - c) < 18 for a, b, c in placed):
            continue
        rr = math.hypot(x, z) or 1
        nx, nz = x / rr, z / rr
        box(g, (x + nx - 1, y - 1, z + nz - 1), (x + nx + 1, y + 1, z + nz + 1), "glow")
        placed.append((x, y, z))
        if len(placed) >= 12:
            break

    return {"mass": g, "detail": [build_detail(ctx)], "collision": COLLISION, "walkable": WALKABLE,
            "preview": PREVIEW, "far": {"block": 6, "threshold": 0.3, "min_y": 0}}


def build_detail(ctx):
    """0.5-stud dressing at the south arch (the plaza side): gumdrop trim, lollipops, jelly lamps, sign plate."""
    d = LGrid((-20, -1, 18), (20, 32, 40), 0.5, seed=ctx.seed + 100)
    d.piece("Arch")
    face = DRUM_R * math.cos(math.pi / 8) + 0.5   # the octagon apothem: flush with the wafer face
    # gumdrops round the arch opening (half sunk into the wafer)
    cols = ["leaf", "accent", "leaf_alt", "flower_b"]
    pts = [(-ARCH_W / 2 - 1.5, y) for y in range(2, int(ARCH_H), 4)] + [(ARCH_W / 2 + 1.5, y) for y in range(2, int(ARCH_H), 4)]
    pts += [(x, ARCH_H + 3.5) for x in range(-6, 7, 4)]
    for i, (x, y) in enumerate(pts):
        blob(d, (x, y, face + 0.5), (1.5, 1.5, 1.25), cols[i % 4], q=0.5, p=2.2)
    # sign plate over the arch (v2): on the wafer between the arch top (y 20) and the icing rim (y 30), standing 1.5
    # proud on a biscuit frame, so the rim and its drips never cover it
    box(d, (-6, ARCH_H + 6, face - 0.5), (6, ARCH_H + 11, face + 1.0), "soil.shade")
    box(d, (-5.5, ARCH_H + 6.5, face + 1.0), (5.5, ARCH_H + 10.5, face + 1.5), "trim")
    box(d, (-6, ARCH_H + 11, face - 0.5), (6, ARCH_H + 11.5, face + 1.5), "roof")
    # two lollipops either side of the arch
    for s in (-1, 1):
        x, z = s * 14, face + 5
        box(d, (x - 0.5, 0, z - 0.5), (x + 0.5, 11, z + 0.5), "trim")
        blob(d, (x, 14, z), (3.5, 3.5, 1.0), "roof", q=0.5, p=2.0)
        lol = blob(d, (x, 14, z), (3.5, 3.5, 1.0), None, q=0.5, p=2.0, mask_only=True)
        ang = np.arctan2(d.ys[None, :, None] - 14, d.xs[:, None, None] - x)
        rr = np.hypot(d.ys[None, :, None] - 14, d.xs[:, None, None] - x)
        d.paint(lol & (((ang * 2 / math.pi + rr * 0.45) % 2) < 1), "trim")
    # jelly lamps on the arch piers
    for s in (-1, 1):
        x = s * (ARCH_W / 2 + 3.5)
        box(d, (x - 1, 9, face), (x + 1, 9.5, face + 2), "trim")
        box(d, (x - 0.75, 9.5, face + 0.25), (x + 0.75, 12, face + 1.75), "glow")
        box(d, (x - 1, 12, face), (x + 1, 12.5, face + 2), "trim")
    # a sugar-cube step at the threshold
    box(d, (-ARCH_W / 2, -1, face - 2), (ARCH_W / 2, 0, face + 3), "stone")
    d.paint(d.is_("stone") & (((d.X // 2) + (d.Z // 2)) % 2 == 0), "trim")
    return d


def _pier(name, sx, sz):
    c = np.array([sx * 15.5, 13.0, sz * 15.5])
    return coll_box(name, c - (7, 13, 7), c + (7, 13, 7), yaw=45)


COLLISION = [
    _pier("PierNE", 1, -1), _pier("PierSE", 1, 1), _pier("PierSW", -1, 1), _pier("PierNW", -1, -1),
    coll_cylinder("DrumRoof", (0, 26, 0), 7, 28, note="the rotunda ceiling is at y 26; this sits on it"),
    coll_cylinder("SwirlLow", (0, 33, 0), 67, 21),
    coll_cylinder("SwirlHigh", (0, 100, 0), 92, 11),
]

WALKABLE = [
    "Rotunda: an octagonal room 34 studs across under the spire, floor y 0 (art floor at y -1..0), ceiling y 26; "
    "four arches 16 wide and 17 tall (stepped to 20 at the centre). Room for the egg altar or chest in the middle.",
    "The arches face N, E, S, W; the summit layout should keep a 16-stud path to the east (gate) and south (plaza).",
    "Candy-cane pillars and lollipops: no collision (thin, players brush past them).",
    "Nothing above the drum is walkable; the swirl has box-ish cylinder colliders only so thrown paint stops.",
]

PREVIEW = {
    "ground": [(-180, -180, 180, 200, 0, "grass.light")],
    "close": {"eye": [24, 7, 66], "target": [0, 30, 0]},
    "mid": {"eye": [210, 140, 300], "target": [0, 105, 0]},
    "far": {"eye": [-150, 80, 980], "target": [0, 105, 0]},
    "hero": {"eye": [130, 120, 200], "target": [0, 100, 0]},
    "sky": ((0xF4, 0xB6, 0xD8), (0xFF, 0xE4, 0xF0)),
    "haze": (0xFF, 0xD3, 0xE8),
    "player": [6, 0, 36],
}
