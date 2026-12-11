"""Glass Crown: Glassreach's landmark, 220 studs tall, on the summit (stage 60, Glass Crown).

A giant crown of ice: a frosted circlet set with lilac gems, raised on four crystal-cluster legs, with eight faceted
shards rising from it and leaning outward (tall ice-blue ones on the four axes, shorter lilac ones between), so from
any side it shows the classic tall-short-tall-short-tall crown outline. Players walk in under the circlet through
four 18-stud arches; overhead a violet crown jewel floats in the middle with glowing facets. 0.5-stud detail at the
south arch: frosted steps, ice lanterns, a sign plate, icicles.

Anchor: crown centre at the summit floor (stage 60, island-local y 125). Yaw 0: arches face the four axes; the east
arch lines up with the stage 59 -> 60 gate when placed at the centre of cell (2,1).
"""
from __future__ import annotations

import math

import numpy as np

from _lmkit import (coll_box, coll_cylinder, LGrid, blob, box, tube, prism, crystal, top_cells, under_cells, surface, hashmask, noise2, shift,
                    _noise3)

META = {
    "name": "L_GlassCrown",
    "island": "Crystal",
    "palettes": ["crystal_e", "crystal_a"],   # E (Glass Crown area) first; A (Frostgate) as an alternate skin
    "height": 220,
    "spec": "world_spec 2.5 and 6.3: 220 tall, 72 x 72, T tier, at most 30,000 tris in at most 8 meshes",
    "placement": {"island": "Crystal", "islandLocal": [320, 125, 192], "yaw": 0,
                  "note": "centre of cell (2,1), the north half of the stage 60 summit, at the summit floor. "
                          "Arches face N, E, S and W; the east arch faces the stage 59 -> 60 gate."},
}

LO, HI = (-48, -6, -48), (48, 226, 48)
BAND_R0, BAND_R1 = 17.0, 23.0   # low circlet over the walk-in rotunda
BAND_Y0, BAND_Y1 = 26.0, 36.0
ARCH_W, ARCH_H = 16.0, 20.0
CROWN_Y0, CROWN_Y1 = 146.0, 162.0   # the crown band at the top
CROWN_R0, CROWN_R1 = 27.0, 33.0


def _ring(g, y0, y1, r0, r1, role, rim=1.5):
    m = prism(g, 0, 0, y0, y1, r1, r1, None, sides=8, rot=22.5, q=1, mask_only=True)
    m &= ~prism(g, 0, 0, y0, y1, r0, r0, None, sides=8, rot=22.5, q=1, mask_only=True)
    g.fill(m, role)
    rims = np.zeros(g.shape, bool)
    for ya, yb in ((y0 - 2, y0), (y1, y1 + 2)):
        rr = prism(g, 0, 0, ya, yb, r1 + rim, r1 + rim, None, sides=8, rot=22.5, q=1, mask_only=True)
        rr &= ~prism(g, 0, 0, ya, yb, r0 - 1, r0 - 1, None, sides=8, rot=22.5, q=1, mask_only=True)
        rims |= rr
    g.fill(rims, "stone")
    return m, rims


def _gems(g, y, r, n=8, size=(3.0, 3.6, 3.0)):
    for k in range(n):
        a = math.radians(22.5 + 360 / n * k)
        px, pz = math.cos(a) * (r + 1.2), math.sin(a) * (r + 1.2)
        # gold bezel (a flat oval one stud proud of the band), then the cabochon in it
        blob(g, (px - math.cos(a) * 1.8, y, pz - math.sin(a) * 1.8), (size[0] + 1.4, size[1] + 1.4, size[2] + 1.4),
             "gold", q=1, p=2.6)
        blob(g, (px + math.cos(a) * 0.8, y, pz + math.sin(a) * 0.8), size, "cloth.shade", q=1, p=2.0)
        g.paint(blob(g, (px + math.cos(a) * 1.6, y + size[1] * 0.35, pz + math.sin(a) * 1.6), (1.2, 1.2, 1.2), None,
                     q=1, mask_only=True), "cloth.light")
        box(g, (px - 1 + math.cos(a) * 2.2, y - 1, pz - 1 + math.sin(a) * 2.2),
            (px + 1 + math.cos(a) * 2.2, y + 1, pz + 1 + math.sin(a) * 2.2), "glow")


def _filigree(g, y0, y1, r, waves):
    """Raised gold wave one stud proud of an octagonal band's faces, skipping the gem settings (at 22.5 + 45k deg)."""
    X, Z = g.xs[:, None, None], g.zs[None, None, :]
    Y = g.ys[None, :, None]
    ang = np.arctan2(Z, X)
    seg = 2 * math.pi / 8
    a = ((ang - math.radians(22.5)) % seg) - seg / 2
    metric = np.hypot(X, Z) * np.cos(a)
    ap = r * math.cos(math.pi / 8)
    shell = (metric > ap - 0.5) & (metric <= ap + 1.4)
    yc = (y0 + y1) / 2
    amp = (y1 - y0) * 0.28
    wave = np.abs(Y - (yc + amp * np.sin(ang * waves))) < 1.05
    trough = np.zeros_like(wave)
    gem_gap = np.abs(((np.degrees(ang) - 22.5) + 22.5) % 45 - 22.5) < 6.5   # keep clear of the bezels
    m = shell & (wave | trough) & ~gem_gap & (Y > y0 + 1.5) & (Y < y1 - 1.5) & ~g.solid
    g.fill(m, "gold")


def build(ctx):
    g = LGrid(LO, HI, 1.0, seed=ctx.seed)
    shard_info = []  # (mask, facet, along, colour family)

    # ---- base: four crystal-cluster legs on the diagonals and a low circlet: the walk-in rotunda ----------------
    g.piece("Base")
    for k in range(4):
        a = math.radians(45 + 90 * k)
        cx, cz = math.cos(a) * 19, math.sin(a) * 19
        out = np.array([math.cos(a), 0, math.sin(a)])
        side = np.array([-math.sin(a), 0, math.cos(a)])
        for off, h, r, lean, fam in ((0.0, 40, 7.0, 0.04, "ice"), (5.0, 26, 4.5, 0.28, "lilac"),
                                     (-5.0, 30, 5.0, 0.24, "ice"), (2.5, 16, 3.5, 0.5, "lilac")):
            p = np.array([cx, -2, cz]) + side * off + out * (2 if off else 0)
            ax = np.array([0, 1, 0]) + out * lean + side * (0.15 * np.sign(off) if off else 0)
            m, fac, al = crystal(g, p, ax, h, r, r * 0.8, r * 0.9, "leaf", sides=6, rot=30 * k + off * 7, q=1)
            shard_info.append((m, fac, al, fam))
    low_ring, low_rims = _ring(g, BAND_Y0, BAND_Y1, BAND_R0, BAND_R1, "snow")
    opening = np.zeros(g.shape, bool)
    for ax_, az_ in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        if ax_:
            opening |= box(g, (min(0, ax_ * 60), -1, -ARCH_W / 2), (max(0, ax_ * 60), ARCH_H, ARCH_W / 2), None, mask_only=True)
        else:
            opening |= box(g, (-ARCH_W / 2, -1, min(0, az_ * 60)), (ARCH_W / 2, ARCH_H, max(0, az_ * 60)), None, mask_only=True)
    g.fill(opening & g.solid & (g.ys[None, :, None] < BAND_Y0 - 2), None)
    prism(g, 0, 0, -1, 0, BAND_R0 + 3, BAND_R0 + 3, "path", sides=8, rot=22.5, q=1)
    # a lid over the rotunda (the stem stands on it)
    prism(g, 0, 0, BAND_Y1 - 2, BAND_Y1 + 2, BAND_R0, BAND_R0, "stone", sides=8, rot=22.5, q=1)

    # ---- stem: a waisted bundle of crystal shafts, narrowing then flaring under the crown (a chess-queen profile) --
    g.piece("Stem")
    core, fac, al = crystal(g, (0, BAND_Y1, 0), (0, 1, 0), CROWN_Y0 - BAND_Y1 + 6, 8.0, 6.0, 0.1, "leaf", sides=6, q=2)
    shard_info.append((core, fac, al, "lilac"))
    for k in range(4):
        a = math.radians(90 * k + 20)
        lo = np.array([math.cos(a) * 12, BAND_Y1 - 1, math.sin(a) * 12])
        mid = np.array([math.cos(a + 0.6) * 6.5, 100.0, math.sin(a + 0.6) * 6.5])
        hi = np.array([math.cos(a + 1.0) * 24, CROWN_Y0 + 2, math.sin(a + 1.0) * 24])
        for p0, p1, r0, r1 in ((lo, mid, 6.0, 4.5), (mid, hi, 4.5, 5.0)):
            d = p1 - p0
            m, fac, al = crystal(g, p0, d, float(np.linalg.norm(d)) + 2, r0, r1, 0.1, "leaf", sides=6, rot=17 * k, q=2)
            shard_info.append((m, fac, al, "ice"))
    # a frosted knop at the waist
    prism(g, 0, 0, 96, 104, 11, 11, "snow", sides=8, rot=22.5, q=2)
    prism(g, 0, 0, 94, 106, 9, 9, "stone", sides=8, rot=22.5, q=2)

    # ---- the crown: band, eight points (tall ice points on the axes, short pearl-tipped ones between) ----------------
    g.piece("Crown")
    band, band_rims = _ring(g, CROWN_Y0, CROWN_Y1, CROWN_R0, CROWN_R1, "snow", rim=2.0)
    for k in range(8):
        tall = k % 2 == 0
        a = math.radians(45 * k)
        out = np.array([math.cos(a), 0, math.sin(a)])
        base = np.array([math.cos(a) * 30, CROWN_Y1, math.sin(a) * 30])
        lean = 0.12 if tall else 0.2
        length = 58.0 if tall else 34.0
        r = 6.5 if tall else 4.5
        m, fac, al = crystal(g, base, np.array([0, 1, 0]) + out * lean, length, r, r * 0.75, 18 if tall else 6,
                             "leaf", sides=6, rot=15 * k, q=2)
        shard_info.append((m, fac, al, "ice" if tall else "lilac"))
        if not tall:
            tip = base + (np.array([0, 1, 0]) + out * lean) / math.sqrt(1 + lean * lean) * (length + 1.5)
            blob(g, tip, (3.5, 3.5, 3.5), "snow", q=1, p=2.0)
        else:
            # two little side spikes at the foot of each tall point
            sd = np.array([-math.sin(a), 0, math.cos(a)])
            for sw in (-1, 1):
                b2 = base + sd * sw * 6 + np.array([0, 1, 0])
                m2, f2, al2 = crystal(g, b2, np.array([0, 1, 0]) + out * 0.3 + sd * sw * 0.35, 16, 3.0, 2.4, 4,
                                      "leaf", sides=6, rot=33 * k, q=1)
                shard_info.append((m2, f2, al2, "lilac"))
    _gems(g, (CROWN_Y0 + CROWN_Y1) / 2, CROWN_R1, n=8)
    # the crown band's gem settings go in the Jewel piece, to keep the Crown piece under the 10,000-tri cap
    yb = g.ys[None, :, None]
    g.relabel(g.is_any("gold", "cloth.shade") & (yb > CROWN_Y0 - 4) & (yb < CROWN_Y1 + 4), "Jewel")

    # ---- the crown jewel floating inside the crown -------------------------------------------------------------------
    g.piece("Jewel")
    jc = np.array([0.0, 184.0, 0.0])
    sl, x, y, z = g.window(jc - 18, jc + 18)
    X, Y, Z = np.floor(x) + 0.5, np.floor(y) + 0.5, np.floor(z) + 0.5
    jm = np.zeros(g.shape, bool)
    jm[sl] = np.abs(X - jc[0]) / 12 + np.abs(Y - jc[1]) / 17 + np.abs(Z - jc[2]) / 12 <= 1.0
    g.fill(jm, "leaf")
    g.paint(jm & (g.ys[None, :, None] >= jc[1]), "leaf.light")
    g.paint(jm & surface(g, jm) & (((g.X + g.Z) // 2 + g.Y) % 5 == 0), "ice.light")
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        px, pz = math.cos(a) * 11.4, math.sin(a) * 11.4
        box(g, (px - 1, jc[1] - 1, pz - 1), (px + 1, jc[1] + 1, pz + 1), "glow")
    # the low circlet's gems glow too (same Neon part)
    _gems(g, (BAND_Y0 + BAND_Y1) / 2, BAND_R1, n=8, size=(2.5, 3.0, 2.5))

    # every Neon voxel in one part (the Jewel piece), so the landmark has one Neon mesh plus the detail lanterns
    g.relabel(g.is_("glow"), "Jewel")

    # ---- paint -------------------------------------------------------------------------------------------------------
    g.piece(None)
    fams = {"ice": ("glass.light", "glass", "glass.shade"), "lilac": ("cloth.light", "cloth", "cloth.shade")}
    jewel = g.piece_mask("Jewel")
    for m, fac, al, fam in shard_info:
        cur = m & g.is_any("leaf") & ~jewel
        lt, bs, sh = fams[fam]
        g.paint(cur & (fac % 3 == 0), lt)
        g.paint(cur & (fac % 3 == 1), bs)
        g.paint(cur & (fac % 3 == 2), sh)
        g.paint(cur & (al > 0.88), "snow")
    # frost on upward faces of the base and the crown band; engraved line on both circlets
    frost = top_cells(g) & (g.piece_mask("Base") | g.piece_mask("Crown")) & ~g.is_any("path", "glow", "gold",
                                                                                       "cloth.shade")
    g.paint(frost, "snow")
    angb = np.floor((np.arctan2(g.zs[None, None, :], g.xs[:, None, None]) + math.pi) / (2 * math.pi) * 48).astype(int)
    for ring_m, y0, y1 in ((low_ring, BAND_Y0, BAND_Y1), (band, CROWN_Y0, CROWN_Y1)):
        side = ring_m & surface(g) & ~top_cells(g)
        g.paint(side & (angb % 3 == 0), "ice.light")                      # panelled, so the band is not a grey wall
        g.paint(ring_m & ((g.ys[None, :, None] == y0 + 1.5) | (g.ys[None, :, None] == y1 - 1.5)), "stone")
    # v2: gold filigree, a raised wave running round each band between the gem settings, with a bead in every
    # trough, and a row of small gold-tipped ice points along the crown band's top rim
    g.piece("Base")
    _filigree(g, BAND_Y0, BAND_Y1, BAND_R1, waves=16)
    g.piece("Crown")
    _filigree(g, CROWN_Y0, CROWN_Y1, CROWN_R1, waves=24)
    g.piece("Crown")
    for k in range(48):
        a = math.radians(360 / 48 * k + 3.75)
        if min(abs(((360 / 48 * k + 3.75) - 45 * j + 180) % 360 - 180) for j in range(8)) < 9:
            continue  # the eight big points stand here
        rr = (CROWN_R1 + 1) * math.cos(math.pi / 8) - 0.5
        px, pz = math.cos(a) * rr, math.sin(a) * rr
        for i, (w, role) in enumerate(((1.5, "ice.light"), (1.0, "ice.light"), (0.5, "gold"))):
            box(g, (px - w, CROWN_Y1 + 2 + i, pz - w), (px + w, CROWN_Y1 + 3 + i, pz + w), role)
    g.piece(None)
    flr = g.is_("path")
    g.paint(flr & (((g.X // 4) + (g.Z // 4)) % 2 == 0), "path.shade")

    return {"mass": g, "detail": [build_detail(ctx)], "collision": COLLISION, "walkable": WALKABLE,
            "preview": PREVIEW, "far": {"block": 8, "threshold": 0.3, "min_y": 0}}


def build_detail(ctx):
    """0.5-stud dressing at the south arch: frosted steps, ice lanterns on posts, a sign plate, icicles."""
    d = LGrid((-16, -1, 16), (16, 30, 40), 0.5, seed=ctx.seed + 100)
    d.piece("Arch")
    face = (BAND_R1 + 1.5) * math.cos(math.pi / 8) + 0.5   # flush with the rim face (octagon apothem)
    # sign plate hanging under the circlet's south face
    box(d, (-5, BAND_Y0 - 7, face - 0.5), (5, BAND_Y0 - 3.5, face + 0.5), "snow")
    box(d, (-5.5, BAND_Y0 - 7.5, face - 0.5), (5.5, BAND_Y0 - 7, face + 0.5), "gold")
    for sx in (-4, 4):
        box(d, (sx - 0.25, BAND_Y0 - 3.5, face - 0.25), (sx + 0.25, BAND_Y0 - 2, face + 0.25), "stone")
    # icicles under the lower rim
    rng = np.random.default_rng(ctx.seed + 5)
    for x in np.arange(-14.5, 15, 1.5):
        ln = float(rng.choice([1.0, 1.5, 2.0, 3.0, 4.0]))
        box(d, (x - 0.5, BAND_Y0 - 2 - ln, face - 1.5), (x, BAND_Y0 - 2, face - 1.0), "snow")
        box(d, (x - 0.5, BAND_Y0 - 2 - ln * 0.4, face - 1.5), (x + 0.5, BAND_Y0 - 2, face - 0.5), "ice.light")
    # ice lanterns on posts either side of the arch
    for s in (-1, 1):
        x, z = s * (ARCH_W / 2 + 3), face + 3
        box(d, (x - 0.5, 0, z - 0.5), (x + 0.5, 7, z + 0.5), "stone")
        box(d, (x - 1.5, 7, z - 1.5), (x + 1.5, 7.5, z + 1.5), "stone")
        box(d, (x - 1, 7.5, z - 1), (x + 1, 10, z + 1), "glow")
        box(d, (x - 1.5, 10, z - 1.5), (x + 1.5, 10.5, z + 1.5), "stone")
        box(d, (x - 0.5, 10.5, z - 0.5), (x + 0.5, 11.5, z + 0.5), "glass")
    # frosted steps at the threshold
    box(d, (-ARCH_W / 2, -1, face - 6), (ARCH_W / 2, 0, face + 2), "snow")
    box(d, (-ARCH_W / 2 + 1, -1, face + 2), (ARCH_W / 2 - 1, -0.5, face + 5), "snow")
    d.paint(d.is_("snow") & (d.ys[None, :, None] < 0.5) & (((d.X // 3) + (d.Z // 3)) % 2 == 0), "ice.light")
    # small crystal clumps either side of the steps
    for s in (-1, 1):
        crystal(d, (s * 13, -0.5, face + 1), (s * 0.3, 1, 0.2), 5, 1.2, 1.0, 1.5, "glass", q=0.5)
        crystal(d, (s * 14.5, -0.5, face + 3), (s * 0.5, 1, 0.4), 3.5, 1.0, 0.8, 1.2, "cloth", q=0.5)
    return d


COLLISION = [
    *[coll_cylinder(f"Leg{n}", (sx * 13.4, 0, sz * 13.4), 38, 7.5)
      for n, sx, sz in (("NE", 1, -1), ("SE", 1, 1), ("SW", -1, 1), ("NW", -1, -1))],
    coll_box("Circlet", (-24.5, 24, -24.5), (24.5, 38, 24.5),
             note="solid lid over the rotunda (the circlet and the stem's foot); the room below stays open"),
    coll_cylinder("Stem", (0, 38, 0), 110, 12, note="only so paint stops; out of reach"),
]

WALKABLE = [
    "Under the crown: an octagonal ice floor about 40 studs across (art floor y -1..0), headroom 24 studs to the low "
    "circlet; four arches 16 wide and 20 tall on the axes. Room for the egg altar or chest in the middle.",
    "Legs: four crystal clusters on the diagonals, cylinder colliders 15 across.",
    "Everything above the low circlet (stem, crown at y 146 to 220, jewel at y 167 to 201) is out of reach.",
]

PREVIEW = {
    "ground": [(-180, -180, 180, 200, 0, "grass")],
    "close": {"eye": [18, 6, 72], "target": [0, 40, 0]},
    "mid": {"eye": [210, 140, 300], "target": [0, 105, 0]},
    "far": {"eye": [-150, 80, 980], "target": [0, 105, 0]},
    "hero": {"eye": [140, 110, 200], "target": [0, 100, 0]},
    "sky": ((0x9C, 0xCB, 0xF2), (0xE6, 0xF2, 0xFF)),
    "haze": (0xDD, 0xF0, 0xFF),
    "player": [6, 0, 40],
}
