"""Family undersides (kit/under3, 13 Dec 2026): one hanging belly per island instead of the shared recipe (square
core dome of rotated cells, three cones and a hollow blob, recoloured per island).

Each island's belly is designed whole, in island-centred studs (u along +x, v along +z), from its own seed, then cut
into square cells that the composer hangs from PARAMS core_top (exterior.under_layout) without turning them, so no
quarter-turn symmetry and no seams to match: every cell samples the same island field. Inside it:
- a shallow off-centre bowl, stretched and turned per island, that drops fast from the core rim (no flat ring: the
  rim lies over the lobes' inner edges and the ramp hides their inner walls);
- 4 or 5 asymmetric major masses in the family's shape, one dominant keel, never mirrored;
- family detail at 1-stud resolution: Meadow earth bulbs and hanging root clusters; Candy chocolate lobes with
  melty drip tongues and long syrup stalactites; Crystal spike clusters on rock mounds; Storm jagged slate blades;
  the hub a grounded rock mass with boulder lobes;
- 2 or 3 hollows (pockets rising into the belly) painted rock.dark with grain (4-stud mottle of three dark roles);
- steps of 8 studs (6 on the hub) on a 4-stud plan: no 1-stud risers to catch the sky as cracks.
Painting is the family's own value ramp, darkening with depth, so the underside silhouettes darker than the sky; the
band edges sit on the step levels (no extra faces on the shared atlas).

Also here: the clustered hanging root tangle (T_Rock_UnderHangRoots) and the floating fragment variants
(T_Rock_Fragment_*: cone, twin point, broken slab, leaning shard).
"""
from __future__ import annotations

import math
import os
import sys
from functools import lru_cache

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, _HERE)
sys.path.insert(0, os.path.dirname(_HERE))
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(_HERE))))  # tools/voxel (voxkit), run directly
import _exterior as EX  # noqa: E402
from voxkit import noise  # noqa: E402
from _helpers_terrain import smoothstep  # noqa: E402

# island -> family, plan size, grid height (deepest row: core_top - H stays above the island floor, -255), cells per
# side, step and plan block. Seeds differ per island: no two bellies share a layout.
ISLANDS = {
    "Meadow": dict(family="meadow", half=256, H=236, cells=4, seed=7301, step=8, q=4),
    "Candy": dict(family="candy", half=256, H=220, cells=4, seed=7302, step=8, q=4),
    "Crystal": dict(family="crystal", half=256, H=220, cells=4, seed=7303, step=8, q=4),
    "Storm": dict(family="storm", half=256, H=236, cells=4, seed=7304, step=8, q=4),
    "Hub": dict(family="hub", half=152, H=132, cells=2, seed=7305, step=6, q=4),
}
EDGE = 40        # depth below the core top at the core rim (exterior.CORE_EDGE_DEPTH: the lobes end below it)
HUB_EDGE = 3     # the hub belly hangs straight from its rim cliffs' bottoms


def cell_size(island: str) -> int:
    c = ISLANDS[island]
    return 2 * c["half"] // c["cells"]


def closed_sides(island: str, i: int, j: int) -> list[str]:
    """+y always (tucked under the core top); the sides that meet another cell of the same belly (no seam faces)."""
    n = ISLANDS[island]["cells"]
    out = ["+y"]
    if i > 0:
        out.append("-x")
    if i < n - 1:
        out.append("+x")
    if j > 0:
        out.append("-z")
    if j < n - 1:
        out.append("+z")
    return out


# ---- shapes ----------------------------------------------------------------------------------------------------------
def _rot(du, dv, a):
    c, s = math.cos(a), math.sin(a)
    return du * c + dv * s, -du * s + dv * c


def _oct(du, dv):
    """Octagonal distance (crystal facets): max of the axis and diagonal norms."""
    return np.maximum(np.maximum(np.abs(du), np.abs(dv)), (np.abs(du) + np.abs(dv)) / 1.4142)


class Field:
    """The island belly before cutting: t (depth below the core top per 1-stud column), kind (what paints the column)
    and tag (feature id, for per-feature colour)."""

    def __init__(self, island: str):
        c = ISLANDS[island]
        self.island, self.c = island, c
        self.half = c["half"]
        self.N = 2 * self.half
        ax = np.arange(self.N) - self.half + 0.5
        self.U = np.broadcast_to(ax[:, None], (self.N, self.N))
        self.V = np.broadcast_to(ax[None, :], (self.N, self.N))
        self.rng = np.random.default_rng(c["seed"])
        self.seed = c["seed"]
        self.de = self.half - np.maximum(np.abs(self.U), np.abs(self.V))   # distance to the core rim
        self.kind = np.zeros((self.N, self.N), np.int8)   # 0 belly, 1 mass, 2 fine A, 3 fine B, 4 hollow, 5 tip
        self.tag = np.zeros((self.N, self.N), np.int32)
        self.tipd = np.full((self.N, self.N), 0.0)         # rows from the column bottom that paint as a tip

    def disc(self, cu, cv, r):
        """Index window (slices) of a disc's bounding box, and its U, V."""
        x0 = max(0, int(cu - r + self.half) - 1)
        x1 = min(self.N, int(cu + r + self.half) + 2)
        z0 = max(0, int(cv - r + self.half) - 1)
        z1 = min(self.N, int(cv + r + self.half) + 2)
        return (slice(x0, x1), slice(z0, z1))


def _base(F: Field, edge: float, shelf=(30, 52), bowl=(56, 86), ramp=(14, 40)):
    """Off-centre, stretched, warped bowl that leaves the rim (depth `edge`) through a short varying ramp."""
    rng, U, V, s = F.rng, F.U, F.V, F.seed
    wu = (EX.vnoise(U, V, 150.0, s + 1) - 0.5) * 70
    wv = (EX.vnoise(U, V, 150.0, s + 2) - 0.5) * 70
    cu, cv = rng.uniform(-0.2, 0.2, 2) * F.half
    a = rng.uniform(0, math.pi)
    ra, rb = F.half * rng.uniform(0.85, 1.0), F.half * rng.uniform(0.6, 0.78)
    x, z = _rot(U + wu - cu, V + wv - cv, a)
    rho = np.sqrt((x / ra) ** 2 + (z / rb) ** 2)
    bw = rng.uniform(*bowl) * np.clip(1 - rho ** 2, 0, 1) ** 0.8
    sh = shelf[0] + (shelf[1] - shelf[0]) * EX.vnoise(U, V, 90.0, s + 3)
    rw = ramp[0] + (ramp[1] - ramp[0]) * EX.vnoise(U, V, 70.0, s + 4)
    rmp = smoothstep(F.de / rw) ** 0.7
    # slow undulation over the belly so the step contours wander (no rings)
    und = (EX.vnoise(U, V, 64.0, s + 5, octaves=2) - 0.5) * 34
    t = edge + rmp * (sh + bw + und * smoothstep((F.de - 20) / 40))
    return t, (cu, cv)


def _mass_sites(F: Field, n: int, centre, rmin=30, rmax=None, sizes=(80, 60, 50, 42, 36)):
    """n asymmetric mass sites: (u, v, R), the first the dominant keel, all clear of the rim ramp, none mirrored."""
    rng = F.rng
    rmax = rmax or F.half * 0.68
    out = []
    a0 = rng.uniform(0, 2 * math.pi)
    tries = 0
    while len(out) < n and tries < 600:
        tries += 1
        k = len(out)
        R = sizes[min(k, len(sizes) - 1)] * rng.uniform(0.85, 1.15) * F.half / 256
        r = rng.uniform(rmin, 70) if k == 0 else rng.uniform(rmin + 70, rmax)
        a = a0 + rng.uniform(0, 2 * math.pi) if k else a0
        u, v = centre[0] + r * math.cos(a), centre[1] + r * math.sin(a)
        if max(abs(u), abs(v)) + R * 0.8 > F.half - 30:
            continue
        if any(math.hypot(u - p, v - q) < (R + S) * 0.92 for p, q, S in out):
            continue
        # no two sites mirrored through the centre
        if any(math.hypot(u + p - 2 * centre[0], v + q - 2 * centre[1]) < 40 for p, q, S in out):
            continue
        out.append((u, v, R))
    return out


def _hollows(F: Field, t, n, avoid):
    """Pockets rising into the belly where it hangs deep enough, away from the masses; two-level floors."""
    rng = F.rng
    got, tries = 0, 0
    while got < n and tries < 300:
        tries += 1
        u, v = rng.uniform(-0.7, 0.7, 2) * F.half
        R = rng.uniform(11, 18) * F.half / 256 + 4
        if any(math.hypot(u - p, v - q) < R + S * 0.9 for p, q, S in avoid):
            continue
        sl = F.disc(u, v, R)
        d = np.hypot(F.U[sl] - u, F.V[sl] - v)
        if (t[sl][d < R] < EDGE + 34).any() or F.de[sl].min() < 40:
            continue
        dep = rng.uniform(16, 26)
        inner = d < R * 0.55
        pocket = np.where(d < R, dep * 0.6, 0) + np.where(inner, dep * 0.4, 0)
        t[sl] = t[sl] - pocket
        F.kind[sl][d < R] = 4
        avoid.append((u, v, R))
        got += 1


def _quantise(F: Field, t, q, step, lo, hi):
    t = EX.coarse_plan(t, q)
    return np.clip(np.round(t / step) * step, lo, hi)


# ---- families --------------------------------------------------------------------------------------------------------
def _tips(F: Field, n: int):
    """Tip depths for n masses: the keel near the island floor, the others spread between a third and three quarters
    of the way down (never two alike)."""
    H = F.c["H"]
    out = [H - 10 - F.rng.uniform(0, 8)]
    fr = np.sort(F.rng.uniform(0.42, 0.74, n - 1))[::-1]
    out += [float(H * f) for f in fr]
    return out


def _meadow(F: Field):
    c = F.c
    t, ctr = _base(F, EDGE)
    sites = _mass_sites(F, 5, ctr, sizes=(84, 56, 48, 42, 36))
    rng = F.rng
    tips = _tips(F, len(sites))
    add = np.zeros_like(t)
    bulbs = []
    for k, (u, v, R) in enumerate(sites):
        iu, iv = int(u + F.half), int(v + F.half)
        D = max(20.0, tips[k] - t[iu, iv])
        # an earth bulb: full shoulders under the belly tapering to a rounded tip (an inverted turnip), with 2 to 4
        # smaller round bulbs bunched on its flanks (grapes of earth) and two loose ones on the belly nearby
        parts = [(u, v, R, D, 1.3, 1.7)]
        for _ in range(int(rng.integers(2, 5))):
            a = rng.uniform(0, 2 * math.pi)
            rr = R * rng.uniform(0.45, 0.75)
            parts.append((u + rr * math.cos(a), v + rr * math.sin(a), R * rng.uniform(0.3, 0.45),
                          D * rng.uniform(0.35, 0.55), 2.0, 0.9))
        for _ in range(2):
            a = rng.uniform(0, 2 * math.pi)
            rr = R * rng.uniform(1.15, 1.5)
            Rs = rng.uniform(13, 22)
            parts.append((u + rr * math.cos(a), v + rr * math.sin(a), Rs, Rs * rng.uniform(1.0, 1.6), 1.6, 1.3))
        for (pu, pv, pR, pD, e1, e2) in parts:
            sl = F.disc(pu, pv, pR)
            d = np.hypot(F.U[sl] - pu, F.V[sl] - pv)
            b = pD * np.clip(1 - (d / pR) ** e1, 0, 1) ** e2
            add[sl] = np.maximum(add[sl], b)
            F.kind[sl][d < pR] = 1
            bulbs.append((pu, pv, pR, pD))
    t = t + add * smoothstep((F.de - 24) / 40)
    avoid = [(u, v, R) for u, v, R in sites]
    _hollows(F, t, 3, avoid)
    t = _quantise(F, t, c["q"], c["step"], EDGE, c["H"] - 6)
    # hanging root clusters: from every bulb's underside and in tangles across the belly; 2-stud strands with 1-stud
    # tips, 3 to 6 in a clump so they read as roots, not poles
    spots = []
    for (pu, pv, pR, pD) in bulbs:
        for _ in range(int(rng.integers(1, 3))):
            a, rr = rng.uniform(0, 2 * math.pi), pR * rng.uniform(0.0, 0.55)
            spots.append((pu + rr * math.cos(a), pv + rr * math.sin(a), 1.0))
    while len(spots) < len(bulbs) * 2 + 26:
        u, v = rng.uniform(-0.85, 0.85, 2) * F.half
        spots.append((u, v, 0.7))
    tag = 1
    for (u, v, sc) in spots:
        if min(F.half - abs(u), F.half - abs(v)) < 14:
            continue
        n = int(rng.integers(3, 7))
        for s in range(n):
            ou, ov = rng.uniform(-4.5, 4.5, 2) if s else (0.0, 0.0)
            x = int(u + ou + F.half)
            z = int(v + ov + F.half)
            w = 3 if s == 0 and sc > 0.9 else 2
            if not (1 <= x < F.N - w - 1 and 1 <= z < F.N - w - 1):
                continue
            L = int(rng.uniform(8, 30) * sc * (1.4 if s == 0 else 1.0)) + 4
            top = int(t[x:x + w, z:z + w].max())
            bot = min(top + L, c["H"] - 2)
            t[x:x + w, z:z + w] = np.maximum(t[x:x + w, z:z + w], bot - 4)
            # 1-stud tip, offset to one side: the strand tapers and kinks
            tx, tz = x + int(rng.integers(0, w)), z + int(rng.integers(0, w))
            t[tx, tz] = max(t[tx, tz], bot)
            F.kind[x:x + w, z:z + w] = 2
            F.tag[x:x + w, z:z + w] = tag
            tag += 1
    return t


def _candy(F: Field):
    c = F.c
    t, ctr = _base(F, EDGE, shelf=(26, 44))
    rng = F.rng
    sites = _mass_sites(F, 5, ctr, sizes=(86, 64, 54, 46, 40))
    add = np.zeros_like(t)
    lobes = []
    tips = _tips(F, len(sites))
    for k, (u, v, R) in enumerate(sites):
        # a chocolate lobe: wide, soft, melting (a sagging belly that slumps to a blunt drip), oval and turned
        D = max(20.0, tips[k] - t[int(u + F.half), int(v + F.half)]) * 0.82
        a = rng.uniform(0, math.pi)
        x, z = _rot(F.U - u, F.V - v, a)
        e = rng.uniform(0.7, 0.9)
        d = np.hypot(x, z / e)
        b = D * np.clip(1 - (d / R) ** 1.7, 0, 1) ** 1.25
        add = np.maximum(add, b)
        F.kind[(d < R) & (F.kind == 0)] = 1
        lobes.append((u, v, R, D, a, e))
    t = t + add * smoothstep((F.de - 24) / 40)
    _hollows(F, t, 2, [(u, v, R) for u, v, R in sites])
    t = _quantise(F, t, c["q"], c["step"], EDGE, c["H"] - 6)
    tag = 1
    # melty drip tongues round every lobe's lower edge: rounded ends, lengths uneven (a few long runs)
    for (u, v, R, D, a, e) in lobes:
        ang = rng.uniform(0, 2 * math.pi)
        end = ang + 2 * math.pi
        while ang < end:
            rr = R * rng.uniform(0.62, 0.9)
            x, z = rr * math.cos(ang), rr * math.sin(ang) * e
            pu, pv = u + x * math.cos(a) - z * math.sin(a), v + x * math.sin(a) + z * math.cos(a)
            w = rng.uniform(2.6, 5.0)
            L = rng.uniform(8, 22) * (2.2 if rng.random() < 0.2 else 1.0)
            sl = F.disc(pu, pv, w)
            dd = np.hypot(F.U[sl] - pu, F.V[sl] - pv)
            if dd.size and min(F.half - abs(pu), F.half - abs(pv)) > 12:
                base = t[sl][dd < w].max() if (dd < w).any() else 0
                drip = base + L * np.sqrt(np.clip(1 - (dd / w) ** 2, 0, 1)) ** 0.5
                drip = np.where(dd < w, np.round(drip / 4) * 4, 0)
                m = drip > t[sl]
                t[sl] = np.where(m, np.minimum(drip, c["H"] - 2), t[sl])
                F.kind[sl][m] = 2
                F.tag[sl][m] = tag
                tag += 1
            ang += (w * 2.3 + rng.uniform(1, 6)) / rr
        # syrup stalactites: long, thin, pointed, under the deep middle of the bigger lobes
        for _ in range(int(rng.integers(2, 5)) if R > 50 else int(rng.integers(1, 3))):
            rr, aa = R * rng.uniform(0.0, 0.45), rng.uniform(0, 2 * math.pi)
            pu, pv = u + rr * math.cos(aa), v + rr * math.sin(aa)
            r0, L = rng.uniform(2.5, 4.5), rng.uniform(30, 70)
            sl = F.disc(pu, pv, r0)
            dd = np.hypot(F.U[sl] - pu, F.V[sl] - pv)
            base = t[sl][dd < r0].max() if (dd < r0).any() else 0
            cone = np.where(dd < r0, base - 2 + L * np.clip(1 - dd / r0, 0, 1) ** 0.55, 0)
            cone = np.round(cone / 3) * 3
            m = cone > t[sl]
            t[sl] = np.where(m, np.minimum(cone, c["H"] - 2), t[sl])
            F.kind[sl][m] = 3
            F.tipd[sl][m] = 5
    # icing drips round the core rim, just inside the lobes: short pink-to-purple tongues off the sponge layer
    for k in range(36):
        side = k % 4
        s_ = rng.uniform(-F.half + 30, F.half - 30)
        dd_ = rng.uniform(22, 44)
        pu, pv = [(s_, -F.half + dd_), (F.half - dd_, s_), (s_, F.half - dd_), (-F.half + dd_, s_)][side]
        w = rng.uniform(2.5, 4.2)
        sl = F.disc(pu, pv, w)
        dd = np.hypot(F.U[sl] - pu, F.V[sl] - pv)
        base = t[sl][dd < w].max() if (dd < w).any() else 0
        drip = np.where(dd < w, base + rng.uniform(6, 16) * np.sqrt(np.clip(1 - (dd / w) ** 2, 0, 1)) ** 0.5, 0)
        drip = np.round(drip / 4) * 4
        m = drip > t[sl]
        t[sl] = np.where(m, drip, t[sl])
        F.kind[sl][m] = 5
    return t


def _crystal(F: Field):
    c = F.c
    t, ctr = _base(F, EDGE, shelf=(28, 48))
    rng = F.rng
    sites = _mass_sites(F, 5, ctr, sizes=(64, 52, 44, 38, 34))
    add = np.zeros_like(t)
    for k, (u, v, R) in enumerate(sites):
        # a rock mound under each cluster (the spikes grow out of it)
        D = R * rng.uniform(0.45, 0.6)
        d = np.hypot(F.U - u, F.V - v)
        add = np.maximum(add, D * np.clip(1 - (d / R) ** 2, 0, 1) ** 0.7)
    t = t + add * smoothstep((F.de - 24) / 40)
    _hollows(F, t, 2, [(u, v, R) for u, v, R in sites])
    t = _quantise(F, t, c["q"], c["step"], EDGE, c["H"] - 6)
    tag = 1

    def spike(pu, pv, r, L, glow):
        nonlocal tag
        sl = F.disc(pu, pv, r * 1.42)
        du, dv = F.U[sl] - pu, F.V[sl] - pv
        # 2-stud plan blocks: facets step in clean runs
        du, dv = np.floor(du / 2) * 2 + 1, np.floor(dv / 2) * 2 + 1
        dd = _oct(du, dv)
        inside = dd < r
        if not inside.any():
            return
        base = t[sl][inside].max() - 6
        L = min(L, c["H"] - 4 - base)
        s = np.where(inside, base + L * np.clip(1 - dd / r, 0, 1) ** 1.15, 0)
        s = np.round(s / 6) * 6
        m = s > t[sl]
        t[sl] = np.where(m, np.minimum(s, c["H"] - 2), t[sl])
        F.kind[sl][m] = 3 if glow else 2
        F.tag[sl][m] = tag
        F.tipd[sl][m] = 8
        tag += 1

    tips = _tips(F, len(sites))
    for k, (u, v, R) in enumerate(sites):
        # the cluster: a long main spike off the mound's middle reaching the mass's tip depth, and 3 to 7 satellites
        r0 = R * rng.uniform(0.34, 0.44)
        L0 = max(r0 * 2.5, tips[k] - t[int(u + F.half), int(v + F.half)] + 6)
        spike(u + rng.uniform(-4, 4), v + rng.uniform(-4, 4), r0, L0, k % 2 == 0)
        for i in range(int(rng.integers(3, 8))):
            a, rr = rng.uniform(0, 2 * math.pi), R * rng.uniform(0.3, 0.75)
            r = R * rng.uniform(0.12, 0.26)
            spike(u + rr * math.cos(a), v + rr * math.sin(a), r, r * rng.uniform(2.6, 4.0), rng.random() < 0.25)
    # small clusters scattered on the belly
    for _ in range(16):
        u, v = rng.uniform(-0.82, 0.82, 2) * F.half
        if min(F.half - abs(u), F.half - abs(v)) < 30:
            continue
        for i in range(int(rng.integers(2, 4))):
            r = rng.uniform(3, 6)
            spike(u + rng.uniform(-6, 6), v + rng.uniform(-6, 6), r, r * rng.uniform(2.5, 4.0), rng.random() < 0.15)
    return t


def _storm(F: Field):
    c = F.c
    t, ctr = _base(F, EDGE, shelf=(30, 54))
    rng = F.rng
    sites = _mass_sites(F, 5, ctr, sizes=(78, 60, 50, 44, 38))
    tips = _tips(F, len(sites))
    add = np.zeros_like(t)
    for k, (u, v, R) in enumerate(sites):
        # an angular slate mound under each stack: diamond plan, turned, tapering hard (the blades hang off it)
        x, z = _rot(F.U - u, F.V - v, rng.uniform(0, math.pi / 2))
        d = (np.abs(x) + np.abs(z) * rng.uniform(1.0, 1.5)) / R
        D = (tips[k] - t[int(u + F.half), int(v + F.half)]) * 0.55
        add = np.maximum(add, D * np.clip(1 - d, 0, 1) ** 1.3)
    t = t + add * smoothstep((F.de - 24) / 40)
    avoid = [(u, v, R) for u, v, R in sites]
    _hollows(F, t, 2, avoid)
    t = _quantise(F, t, c["q"], c["step"], EDGE, c["H"] - 6)
    tag = 1

    def blade(pu, pv, L, b, D, a, blk=4, step=8):
        """A slate blade: a long thin plate hanging edge-down, V-section, tapering to both ends, its crest (the bottom
        edge) jagged with saw teeth every 8 to 14 studs."""
        nonlocal tag
        R = L + b
        sl = F.disc(pu, pv, R)
        # plan on blk-stud blocks in world space (clean runs, few faces), measured in the blade's frame
        bu = np.floor(F.U[sl] / blk) * blk + blk / 2
        bv = np.floor(F.V[sl] / blk) * blk + blk / 2
        x, z = _rot(bu - pu, bv - pv, a)
        inside = (np.abs(x) < L) & (np.abs(z) < b)
        if not inside.any():
            return
        base = t[sl][inside].max() - 8
        D = min(D, c["H"] - 4 - base)          # never past the floor (a clipped blade has a flat bottom)
        tooth = rng.uniform(8, 14)
        saw = 1 - 0.38 * ((x / tooth + rng.uniform(0, 1)) % 1.0)
        prof = np.clip(1 - np.abs(z) / b, 0, 1) * np.clip(1 - np.abs(x) / L, 0, 1) ** 0.8
        s_ = np.where(inside, base + D * prof * saw, 0)
        s_ = np.round(s_ / step) * step
        m = s_ > t[sl]
        t[sl] = np.where(m, np.minimum(s_, c["H"] - 2), t[sl])
        F.kind[sl][m] = 2 if tag % 2 else 3
        F.tag[sl][m] = tag
        F.tipd[sl][m] = 4
        tag += 1

    for k, (u, v, R) in enumerate(sites):
        # a shard stack: a long keel blade to the mass's tip depth and 2 to 4 shorter blades crossing it at angles
        a0 = rng.uniform(0, math.pi)
        D0 = max(24.0, tips[k] - t[int(u + F.half), int(v + F.half)] + 8)
        blade(u, v, R, R * rng.uniform(0.28, 0.36), D0, a0)
        for i in range(int(rng.integers(2, 5))):
            a = a0 + rng.choice([-1, 1]) * rng.uniform(0.5, 1.2)
            off = rng.uniform(-0.45, 0.45) * R
            pu, pv = u + off * math.cos(a0), v + off * math.sin(a0)
            blade(pu, pv, R * rng.uniform(0.45, 0.75), R * rng.uniform(0.12, 0.2), D0 * rng.uniform(0.45, 0.8), a)
    # loose shards across the belly
    for _ in range(12):
        u, v = rng.uniform(-0.8, 0.8, 2) * F.half
        if min(F.half - abs(u), F.half - abs(v)) < 34:
            continue
        blade(u, v, rng.uniform(8, 18), rng.uniform(3, 6), rng.uniform(14, 34), rng.uniform(0, math.pi), blk=2, step=6)
    return t


def _hub(F: Field):
    """The hub: a grounded rock mass. From the rim cliffs' bottoms it sweeps in (irregular outline, steps that follow
    the warped contours, not the plaza square) to an off-centre keel and three boulder lobes."""
    c = F.c
    rng, U, V, s = F.rng, F.U, F.V, F.seed
    # outline: 4 to 10 studs inside the cliff face plane (+-144), bulging and tucking along the rim, rounded corners
    ox = 144 - 4 - 6 * EX.vnoise(U, V, 30.0, s + 11)
    r8 = (np.abs(U) ** 6 + np.abs(V) ** 6) ** (1 / 6)
    inside = r8 < ox
    din = np.clip(ox - r8, 0, None)                 # studs in from the outline
    wu = (EX.vnoise(U, V, 70.0, s + 1) - 0.5) * 40
    wv = (EX.vnoise(U, V, 70.0, s + 2) - 0.5) * 40
    # a concave sweep under the rim (like the lobes it replaces), rising fast then levelling into the belly
    # the sweep's rate varies round the rim (14 to 40 studs), so its steps wander in and out instead of ringing the
    # plaza square; rocky bulges hang off the sweep here and there
    rate = 14 + 26 * EX.vnoise(U + wu, V + wv, 55.0, s + 6)
    sweep = 44 * (1 - np.exp(-din / rate)) + 14 * (EX.vnoise(U + wu, V + wv, 40.0, s + 3) - 0.5) * smoothstep(din / 20)
    t = HUB_EDGE + sweep
    for _ in range(9):
        a, rr = rng.uniform(0, 2 * math.pi), rng.uniform(88, 118)
        bu, bv = rr * math.cos(a), rr * math.sin(a)
        Rb = rng.uniform(14, 24)
        d = np.hypot(U - bu, V - bv)
        t = t + rng.uniform(12, 30) * np.clip(1 - d / Rb, 0, 1) ** 0.7 * smoothstep(din / 16)
    sites = [(rng.uniform(-30, 30), rng.uniform(-40, 10), 62.0)]
    a0 = rng.uniform(0, 2 * math.pi)
    for k, (ang, R) in enumerate(((a0 + 2.0, 40.0), (a0 + 3.4, 34.0), (a0 + 5.1, 30.0))):
        r = rng.uniform(58, 80)
        sites.append((sites[0][0] + r * math.cos(ang), sites[0][1] + r * math.sin(ang), R * rng.uniform(0.9, 1.1)))
    add = np.zeros_like(t)
    for k, (u, v, R) in enumerate(sites):
        D = (100 if k == 0 else R * rng.uniform(1.0, 1.4))
        x, z = _rot(U + wu * 0.5 - u, V + wv * 0.5 - v, rng.uniform(0, math.pi))
        d = np.hypot(x, z / rng.uniform(0.75, 0.95))
        # boulder lobe: rounded shoulders, then a taper to a blunt point (an inverted rock, not a bowl)
        b = D * np.clip(1 - d / R, 0, 1) ** 0.75
        add = np.maximum(add, b)
        F.kind[(d < R) & inside] = 1
    t = t + add
    _hollows(F, t, 2, [(u, v, R) for u, v, R in sites])
    t = EX.coarse_plan(t, c["q"])
    st = c["step"]
    t = np.round(t / st) * st
    # the rim lip: 2-stud steps in the first 12 studs, so the edge reads as a rounded lip, not a stepped tray
    lip = np.clip(np.round((HUB_EDGE + sweep) / 2) * 2, 2, 12)
    t = np.where(din < 12, np.maximum(np.minimum(t, 12), lip), t)
    t = np.where(inside, np.clip(t, 2, c["H"] - 4), 0)
    # stalactite clusters under the boulder lobes (square drums)
    for (u, v, R) in sites:
        for _ in range(int(rng.integers(3, 6))):
            a, rr = rng.uniform(0, 2 * math.pi), R * rng.uniform(0.2, 0.7)
            pu, pv = u + rr * math.cos(a), v + rr * math.sin(a)
            r0, L = rng.uniform(3, 6), rng.uniform(14, 34)
            sl = F.disc(pu, pv, r0 * 1.5)
            dd = np.maximum(np.abs(F.U[sl] - pu), np.abs(F.V[sl] - pv))
            if not (dd < r0).any():
                continue
            base = t[sl][dd < r0].max() - 2
            cone = np.where(dd < r0, base + L * np.clip(1 - dd / r0, 0, 1) ** 0.8, 0)
            cone = np.round(cone / 4) * 4
            m = cone > t[sl]
            t[sl] = np.where(m, np.minimum(cone, c["H"] - 2), t[sl])
            F.kind[sl][m] = 2
            F.tipd[sl][m] = 4
    return t


def seal_seams(t, cs):
    """The cells close their shared sides (no seam faces), so the two columns either side of a seam must hang equally
    deep, or the step between them would be a hole: both take the deeper (the step moves one stud into the shallower
    cell, where it is an ordinary face)."""
    t = t.copy()
    n = t.shape[0] // cs
    for _ in range(3):
        for k in range(1, n):
            a = np.maximum(t[k * cs - 1, :], t[k * cs, :])
            t[k * cs - 1, :] = a
            t[k * cs, :] = a
            b = np.maximum(t[:, k * cs - 1], t[:, k * cs])
            t[:, k * cs - 1] = b
            t[:, k * cs] = b
    return t


BUILDERS = {"meadow": _meadow, "candy": _candy, "crystal": _crystal, "storm": _storm, "hub": _hub}


@lru_cache(maxsize=None)
def belly(island: str):
    """(t, kind, tag, tipd) over the whole island belly, cached per process."""
    F = Field(island)
    t = BUILDERS[F.c["family"]](F)
    if F.c["family"] != "hub":
        t = np.clip(t, EDGE, F.c["H"] - 2)
    t = seal_seams(t, cell_size(island))
    return t.astype(int), F.kind.copy(), F.tag.copy(), F.tipd.copy()


# ---- painting --------------------------------------------------------------------------------------------------------
# value ramps by depth below the core top (studs): each family's own materials, darkening downward
RAMP = {
    "meadow": [(16, "soil"), (48, "soil.shade"), (104, "soil.dark"), (1e9, "bark.dark")],
    "candy": [(16, "soil"), (32, "choc.light"), (72, "choc"), (1e9, "choc.shade")],
    "crystal": [(24, "rock"), (56, "rock.shade"), (104, "rock.dark"), (1e9, "rock.dark.dark")],
    "storm": [(24, "rock.shade"), (64, "rock.dark"), (120, "stone.dark"), (1e9, "rock.dark.dark")],
    "hub": [(24, "rock.shade"), (60, "rock.dark"), (1e9, "rock.dark.dark")],   # no soil band: it read as a brown stripe under the H32 rim
}
# fine features (kind 2 / 3 / 5): body role, tip role
FEATURE = {
    "meadow": {2: ("bark.dark", "bark")},
    "candy": {2: ("choc.light", "choc.light"), 3: ("choc.light", "soil"), 5: ("grass", "grass.light")},
    # (no glow role: Neon parts per cell broke the 16 sq stud Neon face rule; the bright tips are glass.light)
    "crystal": {2: ("glass.dark", "glass"), 3: ("glass.dark", "glass.light")},
    "storm": {2: ("stone.dark", "rock.dark.dark"), 3: ("rock.dark", "stone.dark")},
    "hub": {2: ("rock.dark", "rock.dark.dark")},
}
# strata: every third 8-stud level takes the band's accent (band edges are step levels, so no extra faces)
STRATA = {
    "meadow": {"soil": "soil.shade", "soil.shade": "soil.dark", "soil.dark": "bark.dark", "bark.dark": "soil.dark"},
    "candy": {"choc.light": "choc", "choc": "choc.dark", "choc.shade": "choc"},
    "crystal": {"rock": "rock.shade", "rock.shade": "rock.dark", "rock.dark": "rock.shade",
                "rock.dark.dark": "rock.dark"},
    "storm": {"rock.shade": "stone.dark", "rock.dark": "rock.dark.dark", "stone.dark": "rock.dark"},
    "hub": {"rock.shade": "stone.dark", "rock.dark": "rock.shade", "rock.dark.dark": "rock.dark"},
}
HOLLOW = ["rock.dark", "rock.dark.dark", "rock.shade"]   # grain: a 4-stud mottle, mostly rock.dark


def paint(g, island: str, t, kind, tag, tipd, u0: float, v0: float, top_off: int = 0):
    """Colour the belly cell: the family ramp by depth (band edges on the step levels), features and tips, hollows
    rock.dark with grain."""
    fam = ISLANDS[island]["family"]
    W, H, D = g.shape
    s = g.solid
    dep = (H - 1 - g.Y) + top_off                 # depth below the core top
    lo = -1e9
    for end, role in RAMP[fam]:
        g.fill(s & (dep >= lo) & (dep < end), role)
        lo = end
    st = ISLANDS[island]["step"]
    lvl = (np.floor(dep / st) + np.floor((u0 + np.arange(W)) / 512)[:, None, None]).astype(int)
    acc = s & (lvl % 3 == 2)
    for a, b in STRATA[fam].items():
        g.fill(acc & g.is_(a), b)
    tb = t[:, None, :]
    up = tb - 1 - dep                              # rows above the column's bottom
    for k, (body, tip) in FEATURE[fam].items():
        km = (kind == k)[:, None, :]
        # features take their body colour below the belly surface they hang from (the column's quantised base)
        g.fill(s & km & (up < np.maximum(tb - EDGE - 8, 6)), body)
        td = np.maximum(tipd, 2 if k != 5 else 3)[:, None, :]
        g.fill(s & km & (up < td), tip)
    if fam == "crystal":   # the glow tips: only the last 2 rows; the rest of a glow spike is glass
        km = (kind == 3)[:, None, :]
        g.fill(s & km & (up >= 2) & (up < 8), "glass")
    if fam == "meadow":    # root tips a lighter bark on alternate strands
        km = ((kind == 2) & (tag % 2 == 1))[:, None, :]
        g.fill(s & km & (up < 3), "bark.light")
    # hollows: rock.dark with grain on the pocket ceiling and walls (the faces you see looking up into them)
    hm = (kind == 4)[:, None, :]
    bx = (np.floor((u0 + np.arange(W)) / 4)).astype(int)[:, None, None]
    bz = (np.floor((v0 + np.arange(D)) / 4)).astype(int)[None, None, :]
    by = (np.floor(dep / 4)).astype(int)
    r = noise.hash3(bx + 0 * by, by, bz + 0 * by, 991)
    near = (up < 10) & hm & s
    g.fill(near, HOLLOW[0])
    g.fill(near & (r < 0.3), HOLLOW[1])
    g.fill(near & (r > 0.82), HOLLOW[2])


def build_belly(g, ctx, island: str, i: int, j: int):
    """Cell (i along x, j along z) of an island belly."""
    cs = cell_size(island)
    t, kind, tag, tipd = belly(island)
    sl = (slice(i * cs, (i + 1) * cs), slice(j * cs, (j + 1) * cs))
    tc, kc, gc, pc = t[sl], kind[sl], tag[sl], tipd[sl]
    W, H, D = g.shape
    assert (W, D) == tc.shape, (W, D, tc.shape)
    sol = EX.hang_depth_to_solid(np.clip(tc, 0, H), H)
    g.fill(sol, "rock")
    half = ISLANDS[island]["half"]
    paint(g, island, tc, kc, gc, pc, -half + i * cs, -half + j * cs)


def belly_kit(island: str, i: int, j: int) -> str:
    return f"T_Rock_Belly_{island}_R{j}C{i}"


def belly_kits(island: str) -> list[tuple[str, float, float]]:
    """[(KitId, u, v)]: every cell of an island's belly and its centre in island-centred studs (yaw 0)."""
    c = ISLANDS[island]
    cs = cell_size(island)
    return [(belly_kit(island, i, j), -c["half"] + cs * i + cs / 2, -c["half"] + cs * j + cs / 2)
            for j in range(c["cells"]) for i in range(c["cells"])]


BELLY_DEF = '''"""Island belly cell {kid}: cell ({i}, {j}) of {island}'s hanging underside ({family} family; see
_underside_families.py). Hung from PARAMS core_top at yaw 0 by compose/exterior.under_layout (hub: hub.py)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_families as U

META = {{
    "name": "{kid}", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "{isl}",
    "palettes": {pals}, "voxel": 1.0, "size": ({cs}, {H}, {cs}), "budget": {budget},
    "texture": "shared", "collision": "none",
    "closed": {closed},
}}


def build(g, ctx):
    U.build_belly(g, ctx, "{island}", {i}, {j})
'''


def write_defs():
    """Writes the T_Rock_Belly_* defs (one per cell; closed sides differ per cell, so no variants):
    python3 tools/voxel/defs/terrain/exterior/_underside_families.py"""
    n = 0
    for island, c in ISLANDS.items():
        fam = c["family"]
        pals = '["hub"]' if fam == "hub" else f"U.EX.island_palettes({fam!r})"
        for j in range(c["cells"]):
            for i in range(c["cells"]):
                kid = belly_kit(island, i, j)
                src = BELLY_DEF.format(kid=kid, i=i, j=j, island=island, family=fam, isl="any" if fam == "hub" else fam,
                                       pals=pals, cs=cell_size(island), H=c["H"], budget=c.get("budget", 7500),
                                       closed=closed_sides(island, i, j))
                with open(os.path.join(_HERE, kid + ".py"), "w") as fh:
                    fh.write(src)
                n += 1
    print(n, "belly defs")


if __name__ == "__main__":
    write_defs()


# ---- floating fragments ----------------------------------------------------------------------------------------------
def build_fragment(g, ctx):
    """Floating fragment in four shapes (the old one striped cone everywhere): A a turfed cone with a lumpy belly,
    B a twin point, C a broken slab (wide, shallow, tilted break, short drips), D a leaning shard (narrow, tall,
    crooked). Turf on top, a soil band, then rock darkening to the tip in two broad bands (no stripes)."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    sol = np.zeros(g.shape, bool)
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    cx, cz = W / 2, D / 2
    ang = np.arctan2(Z - cz, X - cx)
    ph = rng.uniform(0, 6.3, 3)
    R = W / 2 - 0.5
    top = H - 1
    band = max(1, H // 7)

    def lump(r, k):
        return r * (1 + 0.17 * np.sin(3 * ang + ph[0] + 0.3 * k) + 0.1 * np.sin(5 * ang + ph[1]) +
                    0.06 * np.sin(2 * ang + ph[2]))

    if var == "A":
        cap = max(2, H // 8)
        for y in range(H):
            k = top - y
            kb = k - k % band if k >= cap else k
            if kb < cap:
                r = R * (0.86 + 0.14 * kb / cap)
            else:
                r = R * (1 - (kb - cap) / (H - cap)) ** 0.75
            sol[:, y, :] |= np.hypot(X - cx, Z - cz) <= lump(r, kb // band)
    elif var == "B":
        # twin point: a shallower body that splits into two points of unequal length, set apart
        cap = max(2, H // 8)
        for y in range(H):
            k = top - y
            kb = k - k % band if k >= cap else k
            r = R * (0.86 + 0.14 * kb / cap) if kb < cap else R * max(0.0, 1 - (kb - cap) / (0.45 * H)) ** 0.9
            sol[:, y, :] |= np.hypot(X - cx, Z - cz) <= lump(r, kb // band)
        a = ph[2]
        for f, L in ((0.34, 0.95), (-0.3, 0.7)):
            EX.spike(sol, cx + f * W * np.cos(a), cz + f * D * np.sin(a), top - cap, int(L * (H - cap)),
                     R * (0.5 if L > 0.8 else 0.4), rng, wobble=0.2, band=band, ledge=0.4)
    elif var == "C":
        # broken slab: a thick plate across the full width, its underside a shallow tilted break with short drips
        th = max(3, H // 3)
        tilt = rng.uniform(-0.25, 0.25, 2)
        d = np.hypot((X - cx) / 1.0, (Z - cz) / 0.8)
        plan = d <= lump(R, 0)
        bot = th + (X - cx) * tilt[0] + (Z - cz) * tilt[1] + (np.round(EX.vnoise(X, Z, 5.0, ctx.seed) * 3))
        bot = np.clip(np.round(bot / 2) * 2, 2, H - 2)
        Y = np.arange(H)[None, :, None]
        sol |= plan[:, None, :] & (Y >= (H - bot)[:, None, :])
        for _ in range(3 + W // 8):
            a, rr = rng.uniform(0, 2 * np.pi), rng.uniform(0, R * 0.7)
            EX.spike(sol, cx + rr * np.cos(a), cz + rr * np.sin(a), int(H - th), int(rng.uniform(0.25, 0.6) * H),
                     rng.uniform(0.8, 1.6) * W / 16 + 0.6, rng, band=2, ledge=0.0)
    else:
        # leaning shard: a narrow blade, tall and crooked, leaning off its small turf cap
        a = ph[0]
        lean = 0.8 * R / H * np.array([np.cos(a), np.sin(a)])
        u = (X - cx) * np.cos(a) + (Z - cz) * np.sin(a)
        v = -(X - cx) * np.sin(a) + (Z - cz) * np.cos(a)
        for y in range(H):
            k = top - y
            kb = k - k % band
            f = kb / H
            ox, oz = lean * kb
            uu = u - (ox * np.cos(a) + oz * np.sin(a))
            vv = v - (-ox * np.sin(a) + oz * np.cos(a))
            ra, rb = R * 0.62 * (1 - f) ** 0.7, R * 0.3 * (1 - f) ** 0.5 + 0.6
            sol[:, y, :] |= (uu / max(ra, 0.6)) ** 2 + (vv / rb) ** 2 <= 1
        sol[:, : max(0, int(H * 0.08)), :] = False
    g.fill(sol, "rock")
    dep = (top - g.Y) / max(1, H - 1)
    s = g.solid
    g.fill(s & (dep >= 0.55), "rock.shade")
    g.fill(s & (dep >= 0.8), "rock.dark")
    g.fill(s & (dep < 0.2), "soil")
    t = g.exposed_top()
    g.fill(t & (g.Y >= top - (1 if var != "D" else 2)), "grass")
    side = g.exposed_side()
    sp = side & (g.Y >= top - 2) & (noise.hash3(g.X, 0 * g.Y, g.Z, ctx.seed + 3) < 0.55)
    g.fill(sp, "grass")


# ---- hanging root tangle (Meadow) -------------------------------------------------------------------------------------
def build_root_tangle(g, ctx):
    """T_Rock_UnderHangRoots (0.5-stud tier, 16 x 24 x 16 studs): an earth clod with three or four clumps of roots, each
    a thick (1.5-stud) root that forks into thinner ones and root hairs, plus a few leafy vines. Clustered so it reads
    as a tangle from far below, not a lone pole."""
    var = ctx.params.get("variant", "A")
    W, H, D = g.shape
    rng = np.random.default_rng(ctx.seed)
    top = H - 1
    X = np.arange(W)[:, None] + 0.5
    Z = np.arange(D)[None, :] + 0.5
    # the clod: a lumpy disc 3 to 6 voxels deep that tucks under the surface above
    d = np.hypot(X - W / 2, Z - D / 2)
    deep = 3 + np.round(EX.coarse_plan(EX.vnoise(X, Z, 6.0, ctx.seed) * 4 + 0 * X * Z, 4) / 2) * 2
    clod = d < W / 2 - 2
    Y = np.arange(H)[None, :, None]
    g.fill(clod[:, None, :] & (Y >= (top - deep)[:, None, :]), "soil.shade")
    g.fill(clod[:, None, :] & (Y >= top - 1), "soil")
    n_clumps = {"A": 3, "B": 4}[var]
    for c in range(n_clumps):
        a = c * 2 * np.pi / n_clumps + rng.uniform(-0.5, 0.5)
        rr = rng.uniform(2.0, W / 2 - 7)
        cx, cz = W / 2 + rr * np.cos(a), D / 2 + rr * np.sin(a)
        y0 = int(top - deep[int(min(max(cx, 0), W - 1)), int(min(max(cz, 0), D - 1))])
        L = int(rng.uniform(0.55, 0.95) * (y0 - 1))
        # the main root: 3 voxels thick for most of its length, kinking outward, then 2, then 1
        x, z = cx, cz
        dx, dz = np.cos(a) * 0.12, np.sin(a) * 0.12
        for k in range(L):
            y = y0 - k
            if y < 0:
                break
            th = 3 if k < L * 0.3 else 2 if k < L * 0.8 else 1
            xi, zi = int(round(x)), int(round(z))
            x0, z0 = max(0, xi - th // 2), max(0, zi - th // 2)
            g.data[x0:min(W, x0 + th), y, z0:min(D, z0 + th)] = g.role("bark.dark" if k < L - 2 else "bark")
            if k % 4 == 3:   # kink in 4-row runs (fewer jogs, fewer faces)
                x = min(max(x + 4 * dx + rng.uniform(-0.6, 0.6), 1), W - 3)
                z = min(max(z + 4 * dz + rng.uniform(-0.6, 0.6), 1), D - 3)
            # forks: thinner roots split off and hang beside it
            if k == int(L * 0.3) and k > 0:
                fx, fz = xi + int(rng.choice([-3, 3])), zi + int(rng.choice([-2, 2]))
                EX.strand(g, int(min(max(fx, 0), W - 2)), y, int(min(max(fz, 0), D - 2)),
                          int((L - k) * rng.uniform(0.45, 0.8)), "bark.dark", rng, thick=2, wander=0.06, tip="bark")
        # root hairs round the clump
        for _ in range(2):
            hx = int(min(max(cx + rng.uniform(-4, 4), 0), W - 1))
            hz = int(min(max(cz + rng.uniform(-4, 4), 0), D - 1))
            EX.strand(g, hx, y0, hz, int(L * rng.uniform(0.25, 0.5)), "bark", rng, thick=1, wander=0.08,
                      tip="bark.light")
    # leafy vines between the clumps
    for _ in range({"A": 2, "B": 3}[var]):
        a, rr = rng.uniform(0, 2 * np.pi), rng.uniform(0, W / 2 - 4)
        vx, vz = int(W / 2 + rr * np.cos(a)), int(D / 2 + rr * np.sin(a))
        EX.strand(g, vx, top - 3, vz, int(rng.uniform(0.4, 0.75) * H), "leaf.shade", rng, thick=1, wander=0.1,
                  tip="leaf", leaf="leaf", leaf_p=0.25)
