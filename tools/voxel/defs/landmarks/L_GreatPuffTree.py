"""Great Puff Tree: Puffmeadow's landmark, 200 studs tall, on the summit (stage 20, Puff Tree Crown).

A cloud-pruned giant: a stepped root flare whose big roots dive into the summit plaza, a trunk with a
lazy S-bend and ridged bark, three flat-bottomed puff pads on short branches, and a five-lobe crown 62 studs wide with
cream puff-blossoms and warm glowing seed pods hanging underneath (the beacon at dusk, Lantern Grove). At the trunk
foot a carved hollow faces south over the summit plaza, with a plank door frame, lanterns and steps (0.5-stud detail).

Anchor: trunk centre at the summit floor (stage 20, island-local y 125), placed at island-local (280, 125, 192), 24
studs east of the summit's west cliff edge (v2 layout). Yaw 0: hollow faces +Z (south, toward the centre cell and the
hub). East (+X) is a clear 20-stud avenue between two long roots that dive under the plaza about 50 studs short of the
stage 19 -> 20 gate, so the entry view frames the trunk instead of hitting a wall of roots. The three west roots
overhang the massif cliff.
"""
from __future__ import annotations

import math

import numpy as np

from _lmkit import (LGrid, blob, box, tube, prism, top_cells, under_cells, surface, hashmask, noise2, shift, _noise3,
                    coll_box, coll_cylinder, coll_wedge)

META = {
    "name": "L_GreatPuffTree",
    "island": "Meadow",
    "palettes": ["meadow_a", "meadow_e"],   # A (green, the approved v1 look; reads best at 40 px) first; E (Golden Crown) alternate
    "height": 200,
    "spec": "world_spec 2.5 and 6.3: 200 tall, 64 x 64 canopy, T tier, at most 30,000 tris in at most 8 meshes",
    # v2 (12 Dec, layout request): 40 studs west of the centre of cell (2,1). At (320, 125, 192) the long east roots
    # reached the stage 19 -> 20 gate at x 384 and Meadow_20's entry view was a wall of roots.
    "placement": {"island": "Meadow", "islandLocal": [280, 125, 192], "yaw": 0,
                  "note": "cell (2,1), the north half of the stage 20 summit, 40 studs west of the cell centre, at the "
                          "summit floor; Meadow_20.json references it at stage-local (-40, 0, 0). The stage 19 -> 20 "
                          "gate (island x 384, z 192) is 104 studs due east, on the root avenue's axis. The west "
                          "roots overhang the massif cliff at island x about 252."},
}

LO, HI = (-96, -24, -72), (96, 204, 72)


def build(ctx):
    g = LGrid(LO, HI, 1.0, seed=ctx.seed)
    sx = lambda y: 6.0 * math.sin(y / 120 * math.pi * 1.1)          # noqa: E731  trunk S-bend, x
    sz = lambda y: -3.0 * math.sin(y / 120 * math.pi * 0.8)         # noqa: E731  and z
    TR = lambda y: 18.5 - 7.0 * (min(max(y, 0), 125) / 125) ** 1.2   # noqa: E731  trunk radius (v2: 1.3x at mid range)

    # ---- roots: stepped flare + 6 big roots; the two east ones flank the gate avenue and dive under the plaza -----
    g.piece("Roots")
    for y0, y1, r0, r1 in ((-4, 4, 25, 23.5), (4, 12, 23.5, 22), (12, 22, 22, 20.5)):
        prism(g, 0, 0, y0, y1, r0, r1, "bark", sides=8, rot=22.5, q=2)
    roots = [  # angle (deg, 0 = +X east, 90 = +Z south), reach, end height, start radius, end radius
        (-28, 84, -16, 8.5, 3.5), (28, 82, -16, 8.5, 3.5),           # the gate-avenue pair (tips buried in the plaza)
        (140, 52, -3, 8.0, 3.0), (-148, 50, -3, 8.0, 3.0), (-92, 46, -3, 7.5, 3.0),
        (178, 36, -3, 6.0, 2.5),                                       # the south (+Z) side stays clear for the hollow
    ]
    root_paths = []
    for ang, reach, ey, r0, r1 in roots:
        a = math.radians(ang)
        dx, dz = math.cos(a), math.sin(a)
        wob = math.sin(ang * 0.37) * 4
        pts, rad = [], []
        n = 7
        for i in range(n + 1):
            t = i / n
            rr = 12 + (reach - 12) * t
            # the root leaves the flare high, bulges, then dives into the ground at its tip
            y = 16 * (1 - t) ** 1.5 + ey * t ** 1.4 + 5 * math.sin(t * math.pi) * (1 - t) ** 0.5
            side = wob * math.sin(t * math.pi)
            pts.append((dx * rr - dz * side, y, dz * rr + dx * side))
            rad.append(r0 + (r1 - r0) * t ** 0.8)
        tube(g, pts, rad, "bark", q=2, squash=0.72, p=2.6)
        root_paths.append((ang, pts, rad))
    rootmask = g.piece_mask("Roots")

    # ---- trunk: thick, lazy S-bend, chunky 2-stud steps ---------------------------------------------------------
    g.piece("Trunk")
    tpts, trad = [], []
    for i in range(11):
        y = 14 + i * 11.0
        tpts.append((sx(y), y, sz(y)))
        trad.append(TR(y))
    trunkmask = tube(g, tpts, trad, "bark", q=2, p=2.6)
    # growth ridges: broken horizontal rings standing 1 to 2 studs proud, so the trunk is not only vertical stripes
    rn = _noise3(g.xs[:, None, None] / 1.0, 0 * g.ys[None, :, None], g.zs[None, None, :], 9.0, g.seed + 61)
    for k, ry in enumerate((30, 43, 57, 71, 86, 100, 113)):
        cx_, cz_ = sx(ry), sz(ry)
        dist = np.hypot(g.xs[:, None, None] - cx_, g.zs[None, None, :] - cz_)
        band = (np.abs(np.floor(g.ys[None, :, None] / 2) * 2 + 1 - ry) < 1.5) & (dist < TR(ry) + 1.6) & ~g.solid
        g.fill(band & (rn > 0.38 + 0.04 * (k % 3)), "bark")
    # spiral grooves: one stud deep, a quarter turn every 40 studs of height, carved into the trunk surface
    twist = 2 * math.pi / 160.0
    ang_t = np.arctan2(g.zs[None, None, :] - 0, g.xs[:, None, None] - 0) + twist * g.ys[None, :, None]
    groove = (np.floor((ang_t + 4 * math.pi) / (2 * math.pi) * 30).astype(int) % 5 == 0)
    tsurf = surface(g) & g.piece_mask("Trunk") & (g.ys[None, :, None] > 24) & (g.ys[None, :, None] < 122)
    g.fill(tsurf & groove & (_noise3(g.xs[:, None, None], g.ys[None, :, None], g.zs[None, None, :], 11.0,
                                     g.seed + 67) > 0.3), None)

    # ---- branches and puff pads (cloud-pruned) -----------------------------------------------------------------
    g.piece("Canopy")
    pads = [  # (branch base y, pad centre, pad radii, flat underside y)
        (58, (25, 80, -6), (17, 9, 15), 74),
        (74, (-27, 96, 9), (16, 9, 14), 90),
    ]
    for by, pc, pr, fy in pads:
        bx, bz = sx(by), sz(by)
        mid = (bx + (pc[0] - bx) * 0.6, by + (pc[1] - by) * 0.3, bz + (pc[2] - bz) * 0.6)
        tube(g, [(bx, by, bz), mid, (pc[0] * 0.8, fy + 2, pc[2] * 0.8)], [7.5, 5.5, 4.0], "bark", q=2, p=2.6)
        blob(g, pc, pr, "leaf", q=2, p=2.3, flat_below=fy, wobble=0.06, seed=int(pc[0] * 7))
        for j, (ox, oz, rs) in enumerate(((-0.35, 0.15, 0.62), (0.3, -0.25, 0.55), (0.05, 0.35, 0.5))):
            blob(g, (pc[0] + pr[0] * ox, pc[1] + pr[1] * 0.75, pc[2] + pr[2] * oz),
                 (pr[0] * rs, pr[1] * 0.8, pr[2] * rs), "leaf", q=2, p=2.3, wobble=0.05, seed=j * 13 + int(pc[2]))

    # ---- crown: a cumulus of lobes over a flat-bottomed core, 66 wide, 105 to 200 ---------------------------------
    g.piece("Crown")
    tube(g, [(sx(118), 112, sz(118)), (0, 140, 0)], [11.0, 7.5], "bark", q=2, p=2.6)
    lobes = [((0, 150, 0), (27, 32, 26))]
    ring = [(0, 18, 25, 14), (50, 26, 22, 15), (105, 20, 24, 14), (160, 28, 23, 15), (215, 18, 25, 14), (275, 26, 22, 15),
            (330, 22, 24, 14)]
    for k, (deg, yo, rr, rad) in enumerate(ring):
        a = math.radians(deg)
        lobes.append(((math.cos(a) * rr * 0.82, 136 + yo * 0.35, math.sin(a) * rr * 0.8), (rad, rad * 0.9, rad)))
    for deg, rr, yo, rad in ((20, 15, 166, 15), (140, 16, 168, 14), (260, 15, 164, 15), (80, 0, 182, 15)):
        a = math.radians(deg)
        lobes.append(((math.cos(a) * rr, yo, math.sin(a) * rr), (rad, rad * 0.9, rad)))
    for i, (c, r) in enumerate(lobes):
        blob(g, c, r, "leaf", q=2, p=2.2, flat_below=112, wobble=0.05, seed=31 * i)
    crownmask = g.piece_mask("Crown") & g.is_("leaf")

    # ---- paint: bark (light, with ridges and crevices so the huge trunk is not a dark wall) -------------------------
    bark = g.is_("bark")
    g.paint(bark, "bark.light")
    ang = np.arctan2(g.zs[None, None, :], g.xs[:, None, None]) + twist * g.ys[None, :, None]   # follow the twist
    col = np.floor((ang + 4 * math.pi) / (2 * math.pi) * 44 + 1.5 * _noise3(g.xs[:, None, None], g.ys[None, :, None] / 4,
                                                                              g.zs[None, None, :], 6.0, g.seed + 3))
    brk = _noise3(g.xs[:, None, None], np.floor(g.ys[None, :, None] / 3) * 3, g.zs[None, None, :], 6.0, g.seed + 9)
    g.paint(bark & (col.astype(int) % 3 == 0) & (brk < 0.7), "bark")
    g.paint(bark & (col.astype(int) % 6 == 3) & (brk < 0.45), "bark.shade")
    # groove floors and ridge undersides dark, ridge tops light
    g.paint(bark & under_cells(g, bark, depth=1) & g.piece_mask("Trunk"), "bark.shade")
    g.paint(bark & top_cells(g) & g.piece_mask("Trunk"), "bark.light")
    # moss caps (v2: smoother): one continuous cap on the sky-facing cells of roots and flare, cleaned of specks and
    # pinholes, with drips in coherent runs (smooth noise, not per-cell dice) and big soft light patches
    top = top_cells(g)
    rootb = rootmask & g.is_any("bark", "bark.light", "bark.shade")
    cap = rootb & top & (noise2(g, 16, 3) > 0.22)
    for _ in range(2):
        cap2d = cap.any(1)
        nb = sum(np.roll(cap2d, s_, a) for a in (0, 1) for s_ in (1, -1))
        keep2d = cap2d & (nb >= 2)
        fill2d = ~cap2d & (nb >= 3) & (rootb & top).any(1)
        cap = (cap & keep2d[:, None, :]) | (rootb & top & fill2d[:, None, :])
    g.paint(cap, "grass")
    g.paint(cap & (noise2(g, 10, 4) > 0.62), "grass.light")
    side = surface(g) & rootb & ~cap
    run = noise2(g, 4, 5)
    d1 = shift(cap, dy=-1) & side & (run > 0.45)
    d2 = shift(d1, dy=-1) & side & (run > 0.62)
    g.paint(d1 | d2, "grass")
    g.paint(shift(d2, dy=-1) & side & (run > 0.78), "grass.shade")
    # knots (v2): six burls standing proud of the bark, each a light rim, a dark ring and an ink eye
    g.piece("Trunk")
    for ky, ka, kr in ((36, 205, 4.5), (52, 300, 3.5), (66, 40, 4.0), (82, 150, 3.5), (96, 250, 4.5), (108, 340, 3.0)):
        a = math.radians(ka)
        r = TR(ky)
        c = (sx(ky) + math.cos(a) * (r + 0.5), ky, sz(ky) + math.sin(a) * (r + 0.5))
        burl = blob(g, c, (kr, kr * 1.25, kr), None, q=1, p=2.2, mask_only=True)
        g.fill(burl & ~g.solid, "bark.light")
        g.paint(burl, "bark.light")
        g.paint(blob(g, c, (kr * 0.7, kr * 0.9, kr * 0.7), None, q=1, p=2, mask_only=True), "bark.shade")
        g.paint(blob(g, c, (kr * 0.38, kr * 0.5, kr * 0.38), None, q=1, p=2, mask_only=True), "ink")
    g.piece(None)

    # ---- paint: foliage (lit tops, big tone clumps, shaded flat undersides) -------------------------------------------
    leaf = g.is_("leaf")
    n3 = _noise3(g.xs[:, None, None], g.ys[None, :, None], g.zs[None, None, :], 14.0, g.seed + 41)
    g.paint(leaf & (n3 > 0.62), "leaf.light")
    g.paint(leaf & (n3 < 0.28), "leaf.shade")
    foliage = g.is_any("leaf", "leaf.light", "leaf.shade")
    lt = top_cells(g) & foliage
    g.paint(lt, "leaf.light")
    g.paint(lt & (noise2(g, 9, 43) < 0.3), "leaf")
    g.paint(under_cells(g, foliage, depth=3), "leaf.shade")
    g.paint(under_cells(g, foliage, depth=1), "leaf.dark")
    # puff blossoms: 2 x 2 cream clumps on the upper surfaces, a few lemon ones
    upper = surface(g) & foliage & ~under_cells(g, foliage, depth=4)
    bl = hashmask(g, upper, 0.035, 51, cell=3)
    g.paint(bl, "flower_b")
    g.paint(hashmask(g, upper & ~bl, 0.025, 53, cell=2), "leaf_alt")

    # ---- bracket fungi on the trunk, ivy hanging from pads and crown (close-up detail, cheap) -------------------------
    g.piece("Trunk")
    for ky, ka, w in ((34, 250, 5), (38, 262, 4), (63, 20, 5), (96, 160, 4), (100, 150, 3)):
        a = math.radians(ka)
        r = TR(ky)
        cxk, czk = sx(ky) + math.cos(a) * (r + 1.5), sz(ky) + math.sin(a) * (r + 1.5)
        m = blob(g, (cxk, ky, czk), (w, 1.5, w), None, q=1, p=2.2, mask_only=True) & ~g.solid
        g.fill(m, "roof")
        g.paint(m & top_cells(g), "roof.light")
    rng0 = np.random.default_rng(ctx.seed + 3)
    for pname in ("Canopy", "Crown"):
        g.piece(pname)
        fol = g.piece_mask(pname) & g.is_any("leaf.dark", "leaf.shade")
        und = np.argwhere(under_cells(g, fol, depth=1) & fol)
        rng0.shuffle(und)
        used = []
        for i, j, k in und[:4000]:
            x, y, z = g.xs[i], g.ys[j], g.zs[k]
            if any(abs(x - a) + abs(z - b) < 5 for a, b in used):
                continue
            ln = 3 + int(rng0.integers(0, 7))
            col = box(g, (x - 0.5, y - ln, z - 0.5), (x + 0.5, y, z + 0.5), None, mask_only=True) & ~g.solid
            g.fill(col, "leaf.shade")
            g.paint(col & (g.Y % 3 == 0), "leaf")
            used.append((x, z))
            if len(used) >= (14 if pname == "Canopy" else 22):
                break

    # ---- the hollow: carved alcove facing south (+Z), stepped arch, plank floor ---------------------------------------
    g.piece(None)
    hol = box(g, (-6, 0, 9), (6, 14, 30), None, mask_only=True)
    hol |= box(g, (-5, 14, 9), (5, 16, 30), None, mask_only=True)
    hol |= box(g, (-3, 16, 9), (3, 17, 30), None, mask_only=True)
    g.fill(hol, None)
    g.piece("Roots")
    inner = surface(g) & box(g, (-8, -1, 7), (8, 19, MOUTH_Z - 1), None, mask_only=True)
    g.paint(inner, "bark.shade")
    box(g, (-6, -1, 9), (6, 0, MOUTH_Z - 1), "wood")
    g.paint(box(g, (-6, -1, 9), (6, 0, MOUTH_Z - 1), None, mask_only=True) & ((g.X % 2) == 0), "wood.shade")

    # ---- glowing seed pods hanging under the crown (one Neon part) ----------------------------------------------------
    g.piece("Crown")
    under = under_cells(g, crownmask & g.solid, depth=1)
    cand = np.argwhere(under)
    rng = np.random.default_rng(ctx.seed + 7)
    rng.shuffle(cand)
    placed = []
    for i, j, k in cand:
        x, y, z = g.xs[i], g.ys[j], g.zs[k]
        r = math.hypot(x, z)
        if r < 12 or r > 27 or any(math.hypot(x - a, z - b) < 10 for a, b, _ in placed):
            continue
        drop = 2 + int(rng.integers(0, 5))
        box(g, (x - 0.5, y - drop, z - 0.5), (x + 0.5, y, z + 0.5), "bark.shade")
        box(g, (x - 1.5, y - drop - 3, z - 1.5), (x + 0.5, y - drop, z + 0.5), "glow")
        placed.append((x, z, y))
        if len(placed) >= 10:
            break

    return {"mass": g, "detail": [build_detail(ctx)], "collision": collision(root_paths), "walkable": WALKABLE,
            "preview": PREVIEW, "far": {"block": 8, "threshold": 0.25, "min_y": 0}}


MOUTH_Z = 21.0  # front face of the root flare at the hollow (v2: thicker base)


def build_detail(ctx):
    """0.5-stud detail at the hollow, where players stand: door frame, sign plate, lanterns, steps, mushrooms."""
    d = LGrid((-16, -1, 6), (16, 22, 32), 0.5, seed=ctx.seed + 100)
    d.piece("Hollow")
    mz = MOUTH_Z
    # door frame: two posts and a lintel just proud of the bark, planked
    for s in (-1, 1):
        box(d, (s * 7 - 1, 0, mz - 1), (s * 7 + 1, 15, mz + 1.5), "wood")
        box(d, (s * 7 - 1.5, 0, mz - 1.5), (s * 7 + 1.5, 1, mz + 2), "stone")
    box(d, (-9, 15, mz - 1.5), (9, 17, mz + 1.5), "wood")
    box(d, (-8, 17, mz - 1), (8, 18, mz + 1), "wood.shade")
    wood = d.is_("wood")
    d.paint(wood & ((d.Y // 2) % 3 == 0), "wood.shade")
    d.paint(wood & ((d.X + d.Y) % 7 == 0), "wood.light")
    # sign plate above the lintel (text goes on a SurfaceGui, world_spec 2.4 rule 6)
    box(d, (-4.5, 18, mz + 0.5), (4.5, 21, mz + 1.5), "trim")
    box(d, (-5, 17.5, mz + 0.5), (5, 18, mz + 1.5), "bark")
    box(d, (-5, 21, mz + 0.5), (5, 21.5, mz + 1.5), "bark")
    # lanterns on brackets either side of the door
    for s in (-1, 1):
        x = s * 10
        box(d, (min(x, s * 8), 12.5, mz + 0.25), (max(x, s * 8) + 0.5, 13, mz + 0.75), "metal")
        box(d, (x - 1, 11.5, mz - 0.5), (x + 1, 12, mz + 1.5), "metal")
        box(d, (x - 0.75, 9.5, mz - 0.25), (x + 0.75, 11.5, mz + 1.25), "glow")
        box(d, (x - 1, 9, mz - 0.5), (x + 1, 9.5, mz + 1.5), "metal")
    # a lantern hanging inside the hollow, so the doorway glows
    box(d, (-0.25, 12, 12.75), (0.25, 16, 13.25), "metal")
    box(d, (-1, 10, 12), (1, 12, 14), "glow")
    box(d, (-1.25, 12, 11.75), (1.25, 12.5, 14.25), "metal")
    # steps: two stone steps down from the hollow floor to the plaza
    box(d, (-6, -1, mz + 1), (6, 0, mz + 4), "stone")
    box(d, (-5, -1, mz + 4), (5, -0.5, mz + 6.5), "stone")
    st = d.is_("stone")
    d.paint(st & (((d.X // 3) + (d.Z // 3)) % 2 == 0), "stone.shade")
    # mushrooms on the root flare either side of the door
    for mx, mz2, h in ((-13, mz - 1, 3), (-14.5, mz - 3.5, 2), (13, mz - 0.5, 2.5)):
        box(d, (mx - 0.5, 0, mz2 - 0.5), (mx + 0.5, h, mz2 + 0.5), "trim")
        blob(d, (mx, h + 0.5, mz2), (1.75, 1.0, 1.75), "roof", q=0.5, p=2.2, flat_below=h)
    d.paint(d.is_("roof") & top_cells(d) & (((d.X + d.Z) % 3) == 0), "trim")
    # flowers hugging the front step
    for fx, fz, role in ((-8, 1.5, "flower_a"), (-9.5, 3, "flower_b"), (8.5, 2, "flower_a"), (9.5, 3.5, "leaf_alt"),
                         (-7, 4.5, "leaf_alt"), (7, 5, "flower_b"), (-11, 5, "flower_a"), (11, 6, "flower_b")):
        fz = mz + fz
        box(d, (fx - 0.25, 0, fz - 0.25), (fx + 0.25, 1.0, fz + 0.25), "leaf.shade")
        box(d, (fx - 0.75, 1.0, fz - 0.75), (fx + 0.75, 1.5, fz + 0.75), role)
    return d


def collision(root_paths):
    """At most 8 primitives (world_spec 3.4): a trunk cylinder, a block for the flare behind the hollow, and one
    walk-up wedge per root (all six, v2), fitted to each root's actual path. Format: see _lmkit.coll_*."""
    out = [
        coll_cylinder("Trunk", (2, 15, -4), 150, 15.5, note="y 15 to 165, set 4 studs back so the hollow stays open"),
        coll_box("FlareBack", (-21, 0, -22), (21, 16, 6), note="the low flare behind and beside the hollow"),
    ]
    names = {-28: "RootNE", 28: "RootSE", 140: "RootSW", -148: "RootNW", -92: "RootN", 178: "RootW"}
    for ang, pts, rad in root_paths:
        # inner end: where the root leaves the flare (about 30 percent along); outer end: its tip at ground level
        i_in = 2
        x0, y0, z0 = pts[i_in]
        x1, y1, z1 = pts[-1]
        top_in = y0 + rad[i_in] * 0.72
        top_out = y1 + rad[-1] * 0.72
        width = 2 * (rad[i_in] + rad[-1]) / 2 * 0.95
        out.append(coll_wedge(names.get(ang, f"Root{ang}"), (x0, top_in, z0), (x1, top_out, z1), width,
                              note="walk-up ramp onto the root; the slope rises toward the trunk"))
    return out


WALKABLE = [
    "Hollow: plank floor at y 0 inside the alcove (x -6..6, z 9..20), 14 studs of headroom; players reach about 10 "
    "studs in (the trunk collider's front face is at z 11.5). Chest or egg altar spot. The floor is art only: the "
    "summit terrain under it must reach y 0 (or add a 12 x 1 x 12 floor Part).",
    "Front steps: 0.5-stud stone steps from the hollow to the plaza (detail piece).",
    "East avenue: local x 14..104, |z| < 10 is clear of roots up to y 14. The stage 19 -> 20 gate is at local x 104 "
    "(island x 384, z 192), so arriving players look straight down the avenue at the trunk, framed by the two long roots. The "
    "two long east roots sink below the plaza floor from about local x 53 (island 333) and their tips end buried "
    "at local x 72 to 74, y -16: layout must not cut the plaza terrain there. Their wedge colliders are buried the "
    "same way and only the part above y 0 matters.",
    "West roots (v2 placement): RootW, RootNW and RootSW reach island x 238 to 244, 8 to 14 studs past the summit's "
    "west cliff edge (island x about 252), with their tips at local y -3 (island 122). They overhang the massif "
    "cliff by design. Their wedge colliders overhang with them (bottom face at local y -1), so players can walk out "
    "along those three roots over the drop, exactly as far as the art goes; the fall barrier on that edge should "
    "sit outside the root tips (island x 236 or less) or be dropped there.",
    "Roots (v2): all six roots have a walk-up wedge fitted to the root's own path (slopes 18 to 30 degrees), so "
    "players climb them instead of clipping through. The front corners of the flare either side of the hollow "
    "(x 6..20, z 6..21, below y 16) have no collider of their own (budget of 8 parts): the RootSE and RootSW ramps "
    "and the trunk cylinder cover most of it; expect a little clipping at the very corners.",
    "Nothing above y 16 is walkable; the canopy has no collision.",
]

PREVIEW = {
    "ground": [  # (x0, z0, x1, z1, y, role) for the previews: massif below the west cliff, the summit plaza
        # (island x 252 to 384), stage 19 east of the gate
        (-200, -128, -28, 200, -40, "grass.shade"),
        (-28, -128, 104, 200, 0, "grass"),
        (112, -128, 260, 200, -15, "grass.shade"),
    ],
    "close": {"eye": [26, 7, 62], "target": [0, 34, 0]},
    "mid": {"eye": [210, 140, 300], "target": [0, 100, 0]},
    "far": {"eye": [-150, 80, 980], "target": [0, 100, 0]},
    "hero": {"eye": [120, 120, 190], "target": [0, 95, 0]},
    "sky": ((0x8C, 0xC8, 0xFF), (0xDD, 0xF0, 0xFF)),
    "haze": (0xCF, 0xE6, 0xFF),
    "player": [10, 0, 28],
}
