"""Shared builder for the pass-4 bridges (world/bridges4, 13 Dec 2026): wide decks, flush planks, rails, posts,
lanterns and support arches, in one island style per kit (Meadow wood and rope, Candy wafer and candy, Crystal ice and
glass, footbridges). Used by B_BridgeGrand_32 / B_BridgeGrand_End (the Puff Bridge), C_WaferBridge_32, X_GlassBridge_32
and D_FootBridge.

Walk rules (Cameron, 13 Dec: "you bump over each wood piece when walking over"):
- art never collides: every bridge kit has META collision "layout", so no kit boxes; the layout lays ONE flat
  invisible deck slab per bridge whose top is the deck top (validate_layout.py bridge-deck: no step over 0.2 studs);
- every plank top is flush at the deck top (no per-plank height jitter, no gaps): plank variety is colour, seams and
  staggered ends under the rails only, so the art never pokes above the walk surface and feet never sink into it;
- ends are flush: the deck top meets the ground at the same height, with no kerb, sill or bank block across the
  walkable width.

Frame: the bridge runs along X (length), Z is across; anchor = bottom centre of the grid (KitLoader pivot). y = DT is
the deck top in voxels (META ground_y), so a piece placed at y = ground - DT * voxel has its deck flush with ground.
The walkable width is z in [PW, W - PW): posts and rails stand outside it.
"""
from __future__ import annotations

import math


def h01(*k: int) -> float:
    """Deterministic hash of integers to [0, 1) (no numpy, stable across runs)."""
    v = 2166136261
    for a in k:
        v = ((v ^ (int(a) & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
    v ^= v >> 13
    v = (v * 1274126177) & 0xFFFFFFFF
    return (v & 0xFFFFFF) / float(0x1000000)


def parab(x: float, x0: float, x1: float) -> float:
    """1 at the middle of [x0, x1], 0 at both ends."""
    t = ((x - x0) / max(1e-6, x1 - x0)) * 2 - 1
    return max(0.0, 1 - t * t)


# ---- deck ---------------------------------------------------------------------------------------------------------
def deck(g, st, x0, x1, DT, thick, z0, z1, seed=0):
    """Boards across the bridge (along Z), st['board'] voxels wide along X, one colour each from st['planks']
    (weighted by repeats), a seam colour on each board's first column, a few lighter grain specks; all tops flush at DT.
    Board ends stagger by one voxel at the outer edges only (under the rails, outside the walk)."""
    bw = st.get("board", 3)
    roles = st["planks"]
    for k, bx in enumerate(range(x0, x1, bw)):
        r = h01(k, seed, 11)
        role = roles[int(r * len(roles)) % len(roles)]
        e0 = z0 + (1 if h01(k, seed, 12) < 0.35 else 0)
        e1 = z1 - (1 if h01(k, seed, 13) < 0.35 else 0)
        g.box(bx, DT - thick, e0, min(bx + bw, x1), DT, e1, role)
        # seam: the board's first column, top layer only (flush, a colour line)
        if st.get("seam"):
            g.box(bx, DT - 1, e0, bx + 1, DT, e1, st["seam"])
        # grain specks on the top face (colour only)
        for j in range(e0 + 2, e1 - 2, 5):
            if h01(k, j, seed, 14) < 0.22:
                g.set(bx + 1 + int(h01(k, j, 15) * (bw - 1)), DT - 1, j, st.get("grain", role))
        # nail heads near both rails (still flush)
        if st.get("nail") and bw >= 3:
            for j in (z0 + 2, z1 - 3):
                g.set(bx + bw // 2, DT - 1, j, st["nail"])


def kerb(g, st, x0, x1, DT, thick, z0, z1):
    """Edge beam under the rail line: from the deck underside to one voxel over the deck (outside the walk)."""
    g.box(x0, DT - thick - 1, z0, x1, DT + 1, z1, st["kerb"])
    if st.get("kerb_light"):
        g.box(x0, DT, z0, x1, DT + 1, z1, st["kerb_light"])


def stringers(g, st, x0, x1, DT, thick, zs, h=3):
    for z0, z1 in zs:
        g.box(x0, DT - thick - h, z0, x1, DT - thick, z1, st["beam"])
        if st.get("beam_light"):
            g.box(x0, DT - thick - 1, z0, x1, DT - thick, z1, st["beam_light"])


def arch(g, st, x0, x1, spring, soffit, zs, rt=3, strut_every=6, top=None, role=None):
    """Segmental arch rib per z band from (x0, spring) to (x1, spring) rising to `soffit` at mid-span (rib bottom),
    `rt` voxels thick, with spandrel struts up to `top` every `strut_every` voxels."""
    role = role or st["rib"]
    for z0, z1 in zs:
        for x in range(x0, x1):
            yb = int(round(spring + (soffit - spring) * parab(x + 0.5, x0, x1)))
            g.box(x, yb, z0, x + 1, yb + rt, z1, role)
            if st.get("rib_light"):
                g.box(x, yb + rt - 1, z0, x + 1, yb + rt, z1, st["rib_light"])
            if top is not None and (x - x0) % strut_every == strut_every // 2:
                g.box(x, yb + rt, z0 + (1 if z1 - z0 > 2 else 0), x + 1, top, z1 - (1 if z1 - z0 > 2 else 0),
                      st.get("strut", role))


def pier(g, st, x0, x1, y0, y1, z0, z1, taper=True):
    """Pendant pier (a hanging block at a joint or abutment) that narrows toward its foot."""
    for y in range(y0, y1):
        t = (y1 - y) / max(1, y1 - y0)                     # 1 at the foot
        cut = int(round((z1 - z0) * 0.22 * t)) if taper else 0
        g.box(x0, y, z0 + cut, x1, y + 1, z1 - cut, st["pier"])
    if st.get("pier_band"):
        for y in range(y0 + 2, y1 - 1, 5):
            g.box(x0, y, z0, x1, y + 1, z1, st["pier_band"])
            if taper:
                t = (y1 - y) / max(1, y1 - y0)
                cut = int(round((z1 - z0) * 0.22 * t))
                g.box(x0, y, z0, x1, y + 1, z0 + cut, None)
                g.box(x0, y, z1 - cut, x1, y + 1, z1, None)


# ---- rails --------------------------------------------------------------------------------------------------------
def post(g, st, x0, x1, DT, top, z0, z1, cap=True):
    roles = st["post"]
    g.box(x0, DT, z0, x1, top, z1, roles[0])
    if len(roles) > 1:                                      # stripes (candy cane) or banding
        for y in range(DT, top):
            for z in range(z0, z1):
                for x in range(x0, x1):
                    if ((y + x + z) // st.get("stripe", 2)) % 2 == 1:
                        g.set(x, y, z, roles[1])
    if cap and st.get("cap"):
        g.box(x0 - (1 if x1 - x0 >= 3 else 0), top, z0 - 1 if z0 > 0 else z0, x1 + (1 if x1 - x0 >= 3 else 0),
              top + 1, z1 + 1 if z1 < g.D else z1, st["cap"])
        if st.get("finial"):
            g.box(x0 + (1 if x1 - x0 >= 3 else 0), top + 1, z0 + 1, x1 - (1 if x1 - x0 >= 3 else 0), top + 2,
                  z1 - 1, st["finial"])


def rope(g, st, xa, xb, y, z0, z1, sag=1.5, th=2):
    """A rope (or rail) from xa to xb, `th` voxels thick, sagging `sag` voxels at the middle; twisted colours."""
    r0, r1 = st["rope"]
    for x in range(xa, xb):
        yy = int(round(y - sag * parab(x + 0.5, xa, xb)))
        g.box(x, yy, z0, x + 1, yy + th, z1, r0)
        if ((x // 2) + yy) % 2 == 1:
            g.box(x, yy + th - 1, z0, x + 1, yy + th, z1, r1)


def balusters(g, st, xa, xb, y0, y1, z0, z1, every=4, role=None):
    for x in range(xa + every // 2, xb - 1, every):
        g.box(x, y0, z0, x + 1, y1, z1, role or st["rope"][1])


def lantern(g, st, cx, y, cz, size=2):
    """Lantern on a post top: cap, Neon core `size` voxels, cap and a finial. (cx, cz) = core min corner."""
    cap, body = st.get("lamp_cap", st.get("cap", "metal")), st.get("lamp", "glow")
    g.box(cx - 1, y, cz - 1, cx + size + 1, y + 1, cz + size + 1, cap)
    g.box(cx, y + 1, cz, cx + size, y + 1 + size, cz + size, body)
    g.box(cx - 1, y + 1 + size, cz - 1, cx + size + 1, y + 2 + size, cz + size + 1, cap)
    g.box(cx, y + 2 + size, cz, cx + size, y + 3 + size, cz + size, cap)


def rail_run(g, st, posts, DT, PH, z0, z1, kind):
    """Rails between consecutive posts [(x0, x1)] on one side (z0..z1 the post band)."""
    zc0, zc1 = z0 + (z1 - z0) // 2 - 1, z0 + (z1 - z0) // 2 + 1
    zc0, zc1 = max(z0, zc0), min(z1, max(zc0 + 1, zc1))
    for (a0, a1), (b0, b1) in zip(posts, posts[1:]):
        xa, xb = a1, b0
        if xb <= xa:
            continue
        if kind == "rope":
            rope(g, st, xa, xb, DT + PH - 3, zc0, zc1, sag=st.get("sag", 1.6))
            rope(g, st, xa, xb, DT + PH - 7, zc0, zc1, sag=st.get("sag", 1.6) * 0.7)
            # hangers from the top rope to the kerb every 4 voxels
            for x in range(xa + 2, xb - 1, st.get("hanger_every", 4)):
                yy = int(round(DT + PH - 3 - st.get("sag", 1.6) * parab(x + 0.5, xa, xb)))
                g.box(x, DT + 1, zc0, x + 1, yy, zc0 + 1, st["rope"][1])
        elif kind == "beam":
            g.box(xa, DT + PH - 2, z0, xb, DT + PH, z1, st["rail"])
            if st.get("rail_light"):
                g.box(xa, DT + PH - 1, z0, xb, DT + PH, z1, st["rail_light"])
            balusters(g, st, xa, xb, DT + 1, DT + PH - 2, zc0, zc1, every=st.get("baluster_every", 4),
                      role=st.get("baluster"))
        elif kind == "panel":
            # glass or ice balustrade: top rail, a panel between thin frames
            g.box(xa, DT + PH - 2, z0, xb, DT + PH, z1, st["rail"])
            if st.get("rail_light"):
                g.box(xa, DT + PH - 1, z0, xb, DT + PH, z1, st["rail_light"])
            g.box(xa, DT + 2, zc0, xb, DT + PH - 2, zc1, st["panel"])
            g.box(xa, DT + 1, zc0, xb, DT + 2, zc1, st["rail"])
            for x in range(xa + 4, xb - 2, 8):
                g.box(x, DT + 2, zc0, x + 1, DT + PH - 2, zc1, st.get("panel_frame", st["rail"]))
            if st.get("panel_light"):
                for x in range(xa + 1, xb - 1, 3):
                    y = DT + 3 + (x * 7) % max(1, PH - 6)
                    g.set(x, y, zc0, st["panel_light"])


# ---- whole pieces ---------------------------------------------------------------------------------------------------
def span(g, st, *, DT, thick, PW, PH, posts, rail="rope", arch_spring=None, arch_soffit=None, rib_bands=None,
         beam_bands=None, piers=((0, 2), None), lamps=(), seed=0, kerb_w=None):
    """A bridge span over the whole grid length. posts: [(x0, x1)] along X (half posts at x 0 and L where spans join).
    piers: (x range at x 0, x range at x L) for pendant piers (None: none). lamps: post indices that carry a lantern."""
    L, Hh, W = g.shape
    kw = PW if kerb_w is None else kerb_w
    stringers(g, st, 0, L, DT, thick, beam_bands or [(PW, PW + 3), (W - PW - 3, W - PW)], h=st.get("beam_h", 3))
    if arch_spring is not None:
        arch(g, st, 0, L, arch_spring, arch_soffit, rib_bands or [(PW, PW + 3), (W - PW - 3, W - PW)],
             rt=st.get("rib_t", 3), top=DT - thick - st.get("beam_h", 3), strut_every=st.get("strut_every", 6))
    if piers:
        bands = rib_bands or [(PW, PW + 3), (W - PW - 3, W - PW)]
        za, zb = bands[0][0], bands[-1][1]
        for pr in piers:
            if pr is None:
                continue
            x0, x1 = pr
            pier(g, st, x0, x1, st.get("pier_foot", 0), DT - thick, za - 1, zb + 1)
    deck(g, st, 0, L, DT, thick, 0, W, seed=seed)
    kerb(g, st, 0, L, DT, thick, 0, kw)
    kerb(g, st, 0, L, DT, thick, W - kw, W)
    for side, (z0, z1) in enumerate(((0, PW), (W - PW, W))):
        for i, (x0, x1) in enumerate(posts):
            post(g, st, x0, x1, DT, DT + PH, z0, z1)
            if i in lamps:
                lantern(g, st, x0 + (x1 - x0) // 2 - 1, DT + PH + 1, z0 + (z1 - z0) // 2 - 1)
        rail_run(g, st, posts, DT, PH, z0, z1, rail)


def head(g, st, *, DT, thick, PW, PH, GW, GZ, GH, rail="rope", arch_spring=None, arch_soffit=None, rib_bands=None,
         beam_bands=None, joint=(None, None), lintel=True, seed=0):
    """Bridgehead: land side at x = 0 with two gate posts GW long x GZ wide (the mouth is W - 2 GZ), the deck running
    to the joint at x = L (a half post there), an abutment under the land side and an arch from it to the joint pier.
    joint: (x0, x1) of the half pier at x = L."""
    L, Hh, W = g.shape
    bands = rib_bands or [(PW, PW + 3), (W - PW - 3, W - PW)]
    stringers(g, st, 0, L, DT, thick, beam_bands or bands, h=st.get("beam_h", 3))
    # abutment: a stepped block under the land side, down to the foot
    for y in range(st.get("pier_foot", 0), DT - thick):
        t = (DT - thick - y) / max(1, DT - thick - st.get("pier_foot", 0))
        ext = int(round(GW * (1 - 0.55 * t)))
        cut = int(round(W * 0.12 * t))
        g.box(0, y, cut, max(2, ext), y + 1, W - cut, st["pier"])
    if st.get("pier_band"):
        for y in range(st.get("pier_foot", 0) + 2, DT - thick - 1, 5):
            for z in range(W):
                for x in range(0, GW):
                    if g.data[x, y, z]:
                        g.set(x, y, z, st["pier_band"]) if (x == 0 or z in (0, W - 1) or not g.data[min(GW, x + 1), y, z]) else None
    if arch_spring is not None:
        arch(g, st, GW, L, arch_spring, arch_soffit, bands, rt=st.get("rib_t", 3), top=DT - thick - st.get("beam_h", 3),
             strut_every=st.get("strut_every", 6))
    if joint and joint[0] is not None:
        pier(g, st, joint[0], joint[1], st.get("pier_foot", 0), DT - thick, bands[0][0] - 1, bands[-1][1] + 1)
    deck(g, st, 0, L, DT, thick, 0, W, seed=seed)
    kerb(g, st, GW, L, DT, thick, 0, PW)
    kerb(g, st, GW, L, DT, thick, W - PW, W)
    # gate posts (the mouth) with lanterns, then rails to the joint half post
    for z0, z1 in ((0, GZ), (W - GZ, W)):
        g.box(0, DT - thick, z0, GW, DT + 3, z1, st.get("gate_base", st["pier"]))
        g.box(1, DT + 3, z0 + 1, GW - 1, DT + GH, z1 - 1, st.get("gate", st["post"][0]))
        for y in range(DT + 5, DT + GH - 1, 4):
            g.box(1, y, z0 + 1, GW - 1, y + 1, z1 - 1, st.get("gate_band", st.get("cap", st["post"][0])))
        g.box(0, DT + GH, z0, GW, DT + GH + 1, z1, st.get("cap", st["post"][0]))
        lantern(g, st, GW // 2 - 1, DT + GH + 1, z0 + (z1 - z0) // 2 - 1, size=2)
    if lintel:
        ly = DT + GH - 3
        g.box(1, ly, GZ - 1, GW - 1, ly + 2, W - GZ + 1, st.get("lintel", st["beam"]))
        g.box(2, ly + 2, GZ, GW - 2, ly + 3, W - GZ, st.get("lintel_light", st.get("cap", st["beam"])))
        # hanging sign board in the middle of the lintel
        sw = max(4, (W - 2 * GZ) // 3)
        zc = W // 2
        g.box(GW // 2 - 1, ly - 4, zc - sw // 2, GW // 2 + 1, ly - 1, zc + sw // 2, st.get("sign", st["planks"][0]))
        for zz in (zc - sw // 2 + 1, zc + sw // 2 - 2):
            g.box(GW // 2, ly - 1, zz, GW // 2 + 1, ly, zz + 1, st["rope"][1])
    posts = [(GW, GW + 2), ((GW + L) // 2 - 1, (GW + L) // 2 + 1), (L - 2, L)]
    for z0, z1 in ((0, PW), (W - PW, W)):
        for x0, x1 in posts[1:]:
            post(g, st, x0, x1, DT, DT + PH, z0, z1)
        rail_run(g, st, [(GW - 1, GW)] + posts[1:], DT, PH, z0, z1, rail)
