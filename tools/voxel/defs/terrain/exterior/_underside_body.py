"""Island bodies (kit/under5, 13 Dec 2026, art review 2 items 2, 9, 11): ONE deep rock body per island and the hub,
from the rim's cliff foot down, replacing the rim lobes, the core dome and the belly (they read as a flat ceiling
ring round a plug: a raft, not a floating mountain).

Each body is designed whole in island-local studs from the island's own seed and cut into 3 x 3 cells (hub 2 x 2)
hung at yaw 0; the cells close their shared sides and the columns either side of a seam hang equally deep, so the
seams carry no faces at all.
- Top: each column starts at its rim cell's cliff bottom within 40 studs of the face plane (the cliff runs straight
  into the body, no ledge), at the core top further in (under the stages, hidden).
- Outline: a rounded square 2 to 6 studs behind the face plane, wandering (headlands, buttresses and bastions jut
  from it with their own tapers).
- Depth: from the rim the body drops fast and keeps tapering (no flat ring), merging into 2 or 3 main points 250 to
  340 studs below the core top (about the island's width), with smaller hanging spurs on the flanks.
- Family silhouettes, not just materials:
  Meadow  rounded earth lobes, lumpy, root clusters hanging off every lobe and the rim;
  Candy   cake tiers (24-stud layers, each overhanging the next) with icing runs dripping over every tier edge;
  Crystal a rock body with big crystal clusters erupting from its flanks and points (leaning 3D spikes);
  Storm   basalt: the whole underside broken into 6-stud columns of uneven length, with long shard keels;
  Hub     a grounded boulder mass with two points.
- Big facets: 8-stud steps on an 8-stud plan inside (4 near the outline), voxel detail only at the edges and on
  the family features. Colour: the family ramp by depth, darkening downward.
"""
from __future__ import annotations

import math
import os
import sys
from functools import lru_cache

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
_VOXEL = os.path.dirname(os.path.dirname(os.path.dirname(_HERE)))
for _p in (_HERE, os.path.dirname(_HERE), _VOXEL):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import _exterior as EX  # noqa: E402
from voxkit import noise  # noqa: E402
from _helpers_terrain import smoothstep  # noqa: E402

BODIES = {
    # depth: the main point's tip below the core top; cells per side; plan size (island-local origin x0, z0, N)
    "Meadow": dict(family="meadow", seed=9301, depth=300, cells=3, x0=-16, N=672),
    "Candy": dict(family="candy", seed=9302, depth=290, cells=3, x0=-16, N=672),
    "Crystal": dict(family="crystal", seed=9303, depth=320, cells=3, x0=-16, N=672),
    "Storm": dict(family="storm", seed=9304, depth=270, cells=4, x0=-16, N=672),   # 4 x 4: the columns are dense
    "Hub": dict(family="hub", seed=9305, depth=210, cells=2, x0=-160, N=320),
}
SIZE = {"Hub": (-144.0, 144.0)}        # the rim's face planes (island-local); islands 0..640
INSET = (2.0, 6.0)                      # the outline behind the face plane
RIM_REACH = 40                          # columns this close to the plane start at the cliff bottom


def cell_size(island):
    b = BODIES[island]
    return b["N"] // b["cells"]


# ---- the island's rim (from the composer: same perimeter, same cliff heights) ---------------------------------------
@lru_cache(maxsize=None)
def rim_tops(island):
    """(core_top, {cell: cliff bottom y}, plane lo, plane hi) for an island; the hub's from hub.py's H32 rim."""
    if island == "Hub":
        return -30.0, {}, -144.0, 144.0
    from compose.cli import load_island
    from compose import exterior as CX
    from compose.theme import merged
    _mod, spec = load_island(island)
    ext = CX.ext_of(merged(spec.params.get("theme")))
    tops = {}
    for cell, e, f in CX.perimeter(spec):
        b = f - 0.5 - CX.bluff_height(ext, f)
        tops[cell] = min(tops.get(cell, 1e9), b)
    return float(spec.params.get("core_top", -30.0)), tops, 0.0, 640.0


HUB_TOP = -32.5   # hub.py rock_edge: H32 cliffs, top 0.5 under the lawn


# ---- shapes -----------------------------------------------------------------------------------------------------------
def _rot(du, dv, a):
    c, s = math.cos(a), math.sin(a)
    return du * c + dv * s, -du * s + dv * c


class Body:
    def __init__(self, island):
        b = BODIES[island]
        self.island, self.b = island, b
        self.fam = b["family"]
        self.rng = np.random.default_rng(b["seed"])
        self.seed = b["seed"]
        N, x0 = b["N"], b["x0"]
        ax = x0 + np.arange(N) + 0.5
        self.X = np.broadcast_to(ax[:, None], (N, N))
        self.Z = np.broadcast_to(ax[None, :], (N, N))
        core_top, tops, lo, hi = rim_tops(island)
        self.core_top = core_top
        self.lo, self.hi = lo, hi
        c = (lo + hi) / 2
        self.c = c
        half = (hi - lo) / 2
        self.half = half
        # inward distance from a rounded square (corner radius 36), the outline wandering 2 to 6 in
        rc = 36.0
        qx = np.abs(self.X - c) - (half - rc)
        qz = np.abs(self.Z - c) - (half - rc)
        sd = np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - rc
        inset = INSET[0] + (INSET[1] - INSET[0]) * EX.vnoise(self.X, self.Z, 18.0, self.seed + 1)
        self.r = -sd - inset                 # > 0 inside the outline
        self.inside = self.r > 0
        dplane = np.minimum(np.minimum(self.X - lo, hi - self.X), np.minimum(self.Z - lo, hi - self.Z))
        # top of each column
        if island == "Hub":
            top = np.full((N, N), HUB_TOP)
        else:
            top = np.full((N, N), core_top)
            ci = np.clip(np.floor(self.X / 128).astype(int), 0, 4)
            cj = np.clip(np.floor(self.Z / 128).astype(int), 0, 4)
            for (i, j), y in tops.items():
                m = (ci == i) & (cj == j) & (dplane < RIM_REACH)
                top[m] = y + 1.0      # (pass 6) a stud up into the cliff's rock: never coplanar with rim pieces
        self.top = top
        self.kind = np.zeros((N, N), np.int8)    # 0 body, 2 feature A, 3 feature B, 5 icing / tips
        self.tag = np.zeros((N, N), np.int32)
        self.tipd = np.zeros((N, N))
        self.extra3d = []                        # 3D features (crystals): (x, z, y_top, length, r0, lean, seed)

    def disc(self, x, z, r):
        N, x0 = self.b["N"], self.b["x0"]
        i0, i1 = max(0, int(x - r - x0) - 1), min(N, int(x + r - x0) + 2)
        j0, j1 = max(0, int(z - r - x0) - 1), min(N, int(z + r - x0) + 2)
        return slice(i0, i1), slice(j0, j1)


def _points(B: Body, n, rmin, rmax):
    """n main points (island-local), off-centre and never mirrored, the first the deepest."""
    rng, c = B.rng, B.c
    out = []
    a0 = rng.uniform(0, 2 * math.pi)
    tries = 0
    while len(out) < n and tries < 500:
        tries += 1
        a = a0 + (rng.uniform(1.6, 3.6) * len(out) + rng.uniform(-0.3, 0.3))
        r = rng.uniform(rmin, rmax)
        x, z = c + r * math.cos(a), c + r * math.sin(a)
        if any(math.hypot(x - p, z - q) < B.half * 0.55 for p, q, _ in out):
            continue
        out.append((x, z, r))
    return [(x, z) for x, z, _ in out]


def _depth(B: Body, n_points=3, shoulder=1.0, lump=14.0, spurs=8, lobes=3):
    """Depth below the column top (studs): the rim drop and taper merged with 2 or 3 main points and spurs."""
    rng, X, Z, s = B.rng, B.X, B.Z, B.seed
    D = B.b["depth"]
    wx = (EX.vnoise(X, Z, 160.0, s + 2) - 0.5) * 90
    wz = (EX.vnoise(X, Z, 160.0, s + 3) - 0.5) * 90
    r = np.clip(B.r, 0, None)
    # the rim: 10 below the cliff foot at the outline, then a steep sweep in and down (no ledge, no flat ring)
    rim = 10 + 1.35 * r ** 0.92 * (0.8 + 0.4 * EX.vnoise(X + wx, Z + wz, 90.0, s + 4))
    rel = B.top - B.core_top                       # columns that start high carry that much more rock
    pts = _points(B, n_points, B.half * 0.18, B.half * 0.5)
    body = np.zeros_like(rim)
    for k, (px, pz) in enumerate(pts):
        tip = D * (1.0 if k == 0 else rng.uniform(0.72, 0.86))
        R = B.half * rng.uniform(1.0, 1.25) * (1.1 if k == 0 else 0.9)
        x, z = _rot(X + wx * 0.6 - px, Z + wz * 0.6 - pz, rng.uniform(0, math.pi))
        d = np.hypot(x, z / rng.uniform(0.7, 0.95)) / R
        body = np.maximum(body, tip * np.clip(1 - d ** shoulder, 0, 1) ** 1.35)
    # (pass 6) 2 or 3 secondary hanging lobes merged into the flanks, between the rim and the main points, each its
    # own size and depth, so the silhouette is a cluster of masses and not one stepped cone
    for _ in range(lobes):
        a, rr = rng.uniform(0, 2 * math.pi), B.half * rng.uniform(0.42, 0.62)
        px, pz = B.c + rr * math.cos(a), B.c + rr * math.sin(a)
        Rl = B.half * rng.uniform(0.2, 0.3)
        d = np.hypot(X + wx * 0.4 - px, Z + wz * 0.4 - pz) / Rl
        body = np.maximum(body, D * rng.uniform(0.48, 0.66) * np.clip(1 - d ** 1.3, 0, 1) ** 1.2)
    body = body + rel
    # spurs: smaller hanging points off the flanks of the main points and the rim sweep
    for _ in range(spurs):
        a, rr = rng.uniform(0, 2 * math.pi), B.half * rng.uniform(0.35, 0.75)
        px, pz = B.c + rr * math.cos(a), B.c + rr * math.sin(a)
        Rs = rng.uniform(22, 48) * B.half / 320
        sl = B.disc(px, pz, Rs)
        d = np.hypot(X[sl] - px, Z[sl] - pz) / Rs
        base = np.maximum(rim[sl], body[sl])
        body[sl] = np.maximum(body[sl], base + rng.uniform(40, 90) * np.clip(1 - d, 0, 1) ** 1.2)
    # the taper: nothing hangs deeper than a 60-degree slope from the outline allows, so the body always narrows
    # from the rim down (no vertical wall under the cliffs, no flat ring), whatever the points and spurs do
    cap = 14 + 1.75 * r
    t = np.maximum(rim, np.minimum(body, cap))
    t = t + (EX.vnoise(X, Z, 70.0, s + 6, octaves=1) - 0.5) * 2 * lump * smoothstep(r / 30)
    return np.where(B.inside, t, 0.0), pts


def _steps(t):
    """8-stud steps in the first 56 under the rim, 12 below (big facets where only the silhouette reads)."""
    return np.where(t < 56, np.round(t / 8) * 8, 56 + np.round((t - 56) / 12) * 12)


def _levels(tmax):
    out, L = [], 8
    while L <= tmax + 16:
        out.append(L)
        L += 8 if L < 56 else 12 if L < 128 else 16
    return out


def _drift(B: Body, t, seed_off=0):
    """(pass 6) Quantise the depth into its step levels with each level's outline taken from the field shifted by a
    wandering drift (a random walk, 0 under the rim, up to about +-30 studs deep down, in 4-stud moves), so the step
    rings are not concentric: each layer's centre wanders. A column reaches a level only if it reached every level
    above it, so it stays one hanging mass."""
    rng = np.random.default_rng(B.seed + 77 + seed_off)
    lv = _levels(float(np.nanmax(t)))
    out = np.zeros_like(t)
    alive = B.inside.copy()
    dx = dz = 0.0
    for L in lv:
        k = smoothstep((L - 32) / 60.0)
        dx = float(np.clip(dx + rng.uniform(-7, 7) * k, -30, 30))
        dz = float(np.clip(dz + rng.uniform(-7, 7) * k, -30, 30))
        ix, iz = int(round(dx / 8)) * 8, int(round(dz / 8)) * 8      # whole plan blocks: no 4-stud slivers
        sh = np.roll(np.roll(t, ix, 0), iz, 1)
        half = (8 if L <= 56 else 12 if L <= 128 else 16) / 2
        alive &= sh >= L - half
        out[alive] = L
    return np.where(B.inside, np.maximum(out, 8), 0)


def _quant(B: Body, t):
    """Plan blocks of 8, 4 within 12 of the outline (the silhouette edge keeps its voxel detail); drifting levels."""
    t = _plan(B, t)
    return _drift(B, np.where(B.inside, t, 0))


def _plan(B: Body, t):
    """Plan blocks: 4 within 12 of the outline (the silhouette edge), 8 down to 80, 16 deeper (big facets where the
    body is only seen as a silhouette); the grids nest, so no slivers where they meet."""
    t16 = EX.coarse_plan(t, 16)
    t8 = EX.coarse_plan(t, 8)
    t4 = EX.coarse_plan(t, 4)
    return np.where(B.r < 12, t4, np.where(t8 > 80, t16, t8))


# ---- families ---------------------------------------------------------------------------------------------------------
def _meadow(B: Body):
    t, pts = _depth(B, 3, shoulder=1.7, lump=18.0, spurs=9)
    t = _quant(B, t)
    rng = B.rng
    tag = 1
    # root clusters: along the rim sweep and down every flank, 2-stud strands with 1-stud tips, 3 to 6 per clump,
    # longer near the rim (roots hang off the edge of the turf)
    for _ in range(48):
        x, z = rng.uniform(B.lo + 6, B.hi - 6, 2)
        i, j = int(x - B.b["x0"]), int(z - B.b["x0"])
        if not B.inside[i, j] or B.r[i, j] < 3:
            continue
        near = B.r[i, j] < 40
        for s_ in range(int(rng.integers(3, 7))):
            ox, oz = (rng.uniform(-4, 4, 2) if s_ else (0, 0))
            ii, jj = int(i + ox), int(j + oz)
            w = 3 if s_ == 0 else 2
            if not (1 <= ii < B.b["N"] - w and 1 <= jj < B.b["N"] - w) or not B.inside[ii:ii + w, jj:jj + w].all():
                continue
            L = int(rng.uniform(10, 34) * (1.5 if near else 1.0) * (1.3 if s_ == 0 else 1.0))
            base = int(t[ii:ii + w, jj:jj + w].max())
            t[ii:ii + w, jj:jj + w] = np.maximum(t[ii:ii + w, jj:jj + w], base + L - 4)
            ti, tj = ii + int(rng.integers(0, w)), jj + int(rng.integers(0, w))
            t[ti, tj] = max(t[ti, tj], base + L)
            B.kind[ii:ii + w, jj:jj + w] = 2
            B.tag[ii:ii + w, jj:jj + w] = tag
            tag += 1
    # (pass 6) root-wrapped earth: thick root cables (3 x 3, tapering) hanging 50 to 110 below each main point and
    # lobe, and roots wrapping down the outer faces (strands on the outline running 14 to 40 below the sweep)
    for (px, pz) in pts:
        for _ in range(int(rng.integers(5, 8))):
            x, z = px + rng.uniform(-22, 22), pz + rng.uniform(-22, 22)
            i, j = int(x - B.b["x0"]), int(z - B.b["x0"])
            if not (2 <= i < B.b["N"] - 4 and 2 <= j < B.b["N"] - 4) or not B.inside[i, j]:
                continue
            base = int(t[i:i + 3, j:j + 3].max())
            L = int(rng.uniform(50, 110))
            t[i:i + 3, j:j + 3] = np.maximum(t[i:i + 3, j:j + 3], base + int(L * 0.6))
            t[i + 1:i + 3, j + 1:j + 3] = np.maximum(t[i + 1:i + 3, j + 1:j + 3], base + int(L * 0.85))
            t[i + 1, j + 1] = max(t[i + 1, j + 1], base + L)
            B.kind[i:i + 3, j:j + 3] = 2
            B.tag[i:i + 3, j:j + 3] = tag
            tag += 1
    wrap = B.inside & (B.r < 3) & (noise.hash3(np.floor(B.X / 5).astype(int), np.floor(B.Z / 5).astype(int),
                                               0 * B.X.astype(int), B.seed + 31) < 0.12)
    wl = 14 + 26 * noise.hash3(np.floor(B.X / 5).astype(int), np.floor(B.Z / 5).astype(int), 1 + 0 * B.X.astype(int),
                               B.seed + 32)
    t = np.where(wrap, np.maximum(t, np.round((t + wl) / 2) * 2), t)
    B.kind[wrap] = 2
    return t


def _candy(B: Body):
    t, pts = _depth(B, 2, shoulder=1.3, lump=10.0, spurs=6)
    rng = B.rng
    # cake tiers: the depth snaps to 24-stud layers; each layer's edge overhangs the next (the tier below is pulled in
    # 6 studs by eroding its plan), then icing runs pour over every tier edge
    T = 24
    t = _plan(B, t)
    rng2 = np.random.default_rng(B.seed + 78)
    out = np.zeros_like(t)
    alive = B.inside.copy()
    dx = dz = 0.0
    for L in range(T, int(np.nanmax(t)) + T, T):          # (pass 6) tiers whose centres wander, not concentric
        k = smoothstep((L - 30) / 60.0)
        dx = float(np.clip(dx + rng2.uniform(-10, 10) * k, -36, 36))
        dz = float(np.clip(dz + rng2.uniform(-10, 10) * k, -36, 36))
        sh = np.roll(np.roll(t, int(round(dx / 8)) * 8, 0), int(round(dz / 8)) * 8, 1)
        alive &= sh >= L - T / 2
        out[alive] = L
    t = np.where(B.inside, np.maximum(out, T), 0)
    B.tier = np.round(t / T).astype(int)
    tag = 1
    # runs: at points along each tier's edge (where the next column out is a tier shallower), rounded tongues
    edge = np.zeros_like(t, bool)
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nb = np.roll(np.roll(t, dx, 0), dz, 1)
        edge |= (nb < t) & B.inside
    ei, ej = np.nonzero(edge)
    order = rng.permutation(len(ei))
    used = []
    for n in order[: len(order)]:
        if len(used) > 110:
            break
        i, j = ei[n], ej[n]
        x, z = B.X[i, j], B.Z[i, j]
        if any(abs(x - a) < 14 and abs(z - b_) < 14 for a, b_ in used):
            continue
        used.append((x, z))
        w = rng.uniform(2.6, 5.5)
        L = rng.uniform(8, 22) * (2.3 if rng.random() < 0.18 else 1.0)
        sl = B.disc(x, z, w)
        dd = np.hypot(B.X[sl] - x, B.Z[sl] - z)
        base = t[i, j]
        drip = np.where(dd < w, base + L * np.sqrt(np.clip(1 - (dd / w) ** 2, 0, 1)) ** 0.5, 0)
        drip = np.round(drip / 4) * 4
        m = (drip > t[sl]) & B.inside[sl]
        t[sl] = np.where(m, drip, t[sl])
        B.kind[sl][m] = 5
        B.tag[sl][m] = tag
        tag += 1
    # (pass 6) the signature: a sugar-glass drip cluster under the deepest point, 10 to 14 long glassy drips of
    # different lengths bunched together (glass, light tips)
    px, pz = pts[0]
    for _ in range(int(rng.integers(8, 11))):
        x, z = px + rng.uniform(-26, 26), pz + rng.uniform(-26, 26)
        w = rng.uniform(4.0, 8.0)
        sl = B.disc(x, z, w)
        # square-ish 2-stud plan (a few big glassy facets, not round 1-stud rings)
        dd = np.maximum(np.abs(np.floor(B.X[sl] / 2) * 2 + 1 - x), np.abs(np.floor(B.Z[sl] / 2) * 2 + 1 - z))
        ins = (dd < w) & B.inside[sl]
        if not ins.any():
            continue
        base = t[sl][ins].max() - 6
        L = rng.uniform(40, 120)
        cone = np.where(ins, base + L * np.clip(1 - dd / w, 0, 1) ** 0.7, 0)
        cone = np.round(cone / 8) * 8
        m = cone > t[sl]
        t[sl] = np.where(m, cone, t[sl])
        B.kind[sl][m] = 6
        B.tipd[sl][m] = 6
    return t


def _crystal(B: Body):
    t, pts = _depth(B, 3, shoulder=1.0, lump=8.0, spurs=6)
    t = _quant(B, t)
    rng = B.rng
    # big crystal clusters erupting from the body: on every main point (pointing down, the longest) and from the
    # flanks (leaning out), each a cluster of 3 to 6 leaning octagonal spikes whose roots sit inside the rock
    sites = [(px, pz, True) for px, pz in pts]
    for _ in range(7):   # flank clusters, most of them out near the rim where the side view sees them
        a, rr = rng.uniform(0, 2 * math.pi), B.half * rng.uniform(0.55, 0.88)
        sites.append((B.c + rr * math.cos(a), B.c + rr * math.sin(a), False))
    # (pass 5b) a ring of clusters right under the cliff foot, leaning out and down, so the band under the high H24
    # cliffs breaks up at once instead of reading as a flat dark wall before the taper
    k_ = 0
    while k_ < 18:
        k_ += 1
        side = int(rng.integers(4))
        a_, d_ = rng.uniform(B.lo + 40, B.hi - 40), rng.uniform(8, 26)
        px, pz = [(a_, B.lo + d_), (B.hi - d_, a_), (a_, B.hi - d_), (B.lo + d_, a_)][side]
        sites.append((px, pz, False))
    # (pass 6) the signature: tall crystal spires, 2 or 3 per main point, hanging straight down from inside the
    # rock 140 to 220 studs (wide, square-ish octagons: a few big facets)
    for (px, pz) in pts:
        for k in range(int(rng.integers(2, 4))):
            x, z = px + rng.uniform(-18, 18), pz + rng.uniform(-18, 18)
            ii, jj = int(x - B.b["x0"]), int(z - B.b["x0"])
            if not (0 <= ii < B.b["N"] and 0 <= jj < B.b["N"]) or not B.inside[ii, jj]:
                continue
            r0 = rng.uniform(18, 26) if k == 0 else rng.uniform(11, 17)
            L = rng.uniform(150, 220) if k == 0 else rng.uniform(100, 160)
            lean = (rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06))
            yroot = float(B.top[ii, jj] - t[ii, jj]) + 14.0
            B.extra3d.append((x, z, yroot, L, r0, lean, int(rng.integers(1 << 30)), True))
    for (px, pz, main) in sites:
        i, j = int(px - B.b["x0"]), int(pz - B.b["x0"])
        if not (0 <= i < B.b["N"] and 0 <= j < B.b["N"]) or not B.inside[i, j]:
            continue
        out = np.array([px - B.c, pz - B.c], float)
        out = out / (np.linalg.norm(out) or 1.0)
        for k in range(int(rng.integers(3, 6))):
            ox, oz = rng.uniform(-10, 10, 2) * (1.6 if main else 1.0)
            x, z = px + ox, pz + oz
            ii, jj = int(x - B.b["x0"]), int(z - B.b["x0"])
            if not (0 <= ii < B.b["N"] and 0 <= jj < B.b["N"]) or not B.inside[ii, jj]:
                continue
            rimsite = B.r[i, j] < 30
            r0 = (rng.uniform(6, 10) if k == 0 else rng.uniform(4, 7)) if rimsite else \
                (rng.uniform(11, 19) if k == 0 else rng.uniform(5, 11))
            L = r0 * rng.uniform(4.5, 7.0) * (1.3 if main and k == 0 else 1.0)
            ln = (0.0 if main and k == 0 else rng.uniform(0.35, 0.6) if rimsite else rng.uniform(0.15, 0.45))
            lean = (out[0] * ln + rng.uniform(-0.12, 0.12), out[1] * ln + rng.uniform(-0.12, 0.12))
            # root: 10 studs up inside the rock above this column's bottom
            yroot = float(B.top[ii, jj] - t[ii, jj]) + 10.0
            B.extra3d.append((x, z, yroot, L, r0, lean, int(rng.integers(1 << 30)), k == 0))
    return t


def _storm(B: Body):
    t, pts = _depth(B, 3, shoulder=1.0, lump=4.0, spurs=2, lobes=2)
    rng = B.rng
    # basalt: 12-stud columns (rows staggered by 6) of uneven length where the silhouette reads: a band under the rim
    # (the cliff's columns carrying on down) and round each main point; the faces between stay big facets
    q = 12
    N, x0 = B.b["N"], B.b["x0"]
    base = _quant(B, t)
    ci = np.floor((B.X - x0) / q).astype(int)
    cj = np.floor((B.Z - x0 + (ci % 2) * 6) / q).astype(int)
    key = ci * 4096 + cj
    rnd = noise.hash3(ci, cj, 0 * ci, B.seed + 11)
    cx = np.clip((ci * q + q // 2), 0, N - 1)
    cz = np.clip((cj * q - (ci % 2) * 6 + q // 2), 0, N - 1)
    zone = (B.r < 13)
    for (px, pz) in pts:
        zone |= np.hypot(B.X - px, B.Z - pz) < B.half * 0.16
    zone &= B.inside & B.inside[cx, cz]
    tc = t[cx, cz]
    extra = np.where(rnd > 0.86, 16 + rnd * 24, np.floor(rnd * 3) * 8)
    # (pass 6) the signature: basalt column bundles, tight under each main point, hanging 30 to 100 further in
    # stepped lengths (organ pipes)
    for (px, pz) in pts:
        core = np.hypot(B.X - px, B.Z - pz) < B.half * 0.09
        extra = np.where(core, 30 + np.floor(rnd * 6) * 12, extra)
    col = np.round((tc + extra) / 8) * 8
    t2 = np.where(zone, np.maximum(col, 8), base)        # a column is one block: no slivers against the 8-plan
    t2 = np.where(B.inside, np.maximum(t2, 8), 0)
    B.kind[:] = np.where(zone, 2 + (rnd > 0.5), 0)
    B.tag[:] = (key % 9973).astype(np.int32)
    # shard keels: under each main point, 2 or 3 long thin blades crossing, jagged crests
    for (px, pz) in pts:
        for k in range(1):
            a = rng.uniform(0, math.pi)
            L, b = rng.uniform(30, 60), rng.uniform(4, 8)
            sl = B.disc(px, pz, L + b)
            x, z = _rot(np.floor(B.X[sl] / 2) * 2 + 1 - px, np.floor(B.Z[sl] / 2) * 2 + 1 - pz, a)
            ins = (np.abs(x) < L) & (np.abs(z) < b) & B.inside[sl]
            if not ins.any():
                continue
            base = t2[sl][ins].max() - 12
            prof = np.clip(1 - np.abs(z) / b, 0, 1) * np.clip(1 - np.abs(x) / L, 0, 1) ** 0.8
            saw = 1 - 0.35 * ((x / rng.uniform(8, 13) + rng.uniform(0, 1)) % 1.0)
            s_ = np.where(ins, base + rng.uniform(30, 60) * prof * saw, 0)
            s_ = np.round(s_ / 6) * 6
            m = s_ > t2[sl]
            t2[sl] = np.where(m, s_, t2[sl])
            B.kind[sl][m] = 5
    return t2


def _hub(B: Body):
    t, pts = _depth(B, 2, shoulder=1.5, lump=7.0, spurs=1, lobes=2)
    t = _quant(B, t)
    return t


BUILD = {"meadow": _meadow, "candy": _candy, "crystal": _crystal, "storm": _storm, "hub": _hub}


def _seal(bot, cs):
    """Columns either side of a seam hang to the same bottom (the cells close their shared sides)."""
    n = bot.shape[0] // cs
    for _ in range(3):
        for k in range(1, n):
            a = np.minimum(bot[k * cs - 1, :], bot[k * cs, :])
            bot[k * cs - 1, :] = a
            bot[k * cs, :] = a
            b = np.minimum(bot[:, k * cs - 1], bot[:, k * cs])
            bot[:, k * cs - 1] = b
            bot[:, k * cs] = b
    return bot


@lru_cache(maxsize=None)
def body(island):
    """(top y, bottom y, kind, tag, tipd, tier, extra3d, y base, grid H) for an island's body."""
    B = Body(island)
    t = BUILD[B.fam](B)
    top = np.where(B.inside, B.top, np.nan)
    # never more than 60 past the design depth below the core top (keels and features included)
    bot = np.where(B.inside, np.maximum(B.top - t, B.core_top - B.b["depth"] - 110), np.nan)
    # the top must seal too: a seam column whose neighbour starts higher takes the higher top
    cs = cell_size(island)
    botf = np.where(B.inside, bot, 1e9)
    botf = _seal(botf, cs)
    bot = np.where(botf > 1e8, np.nan, botf)
    topf = np.where(B.inside, top, -1e9)
    topf = -_seal(-topf, cs)
    top = np.where(topf < -1e8, np.nan, topf)
    ybase = math.floor(np.nanmin(bot)) - 2.5
    ytop = math.ceil(np.nanmax(top)) + 0.5
    H = int(ytop - ybase)
    tier = getattr(B, "tier", None)
    return top, bot, B.kind, B.tag, B.tipd, tier, tuple(B.extra3d), ybase, H


def grid_height(island):
    return body(island)[8]


def y_base(island):
    return body(island)[7]


# ---- painting ---------------------------------------------------------------------------------------------------------
RAMP = {
    # (pass 6) grey and tan rock, earth only in thin bands and at the tips (a deep brown body read as a flat slab)
    "meadow": [(8, "soil"), (44, "rock"), (50, "soil.shade"), (100, "stone.dark"), (106, "soil.dark"),
               (1e9, "rock.dark")],
    "candy": [],      # tiers (below)
    "crystal": [(10, "rock.shade"), (130, "rock.dark"), (1e9, "rock.dark.dark")],
    "storm": [(24, "rock.shade"), (1e9, "rock.dark")],
    "hub": [(30, "rock.shade"), (110, "rock.dark"), (1e9, "rock.dark.dark")],
}
CANDY_TIERS = ["soil", "choc", "choc.light", "choc", "choc.shade", "choc.light", "choc.shade", "choc"]


def paint(g, island, tb, bb, kc, gc, wx, wz, ybase):
    """wx, wz: island-local x and z of the cell's columns (for the strata waves)."""
    fam = BODIES[island]["family"]
    W, H, D = g.shape
    s = g.solid
    core_top = rim_tops(island)[0] if island != "Hub" else HUB_TOP
    yrow = ybase + np.arange(H) + 0.5
    # (pass 6) the strata wave: +-2 studs, held over 16-stud blocks keyed on island position (neighbouring cells
    # agree), so no band runs dead straight
    bx = np.floor(wx / 16)[:, None] * 16
    bz = np.floor(wz / 16)[None, :] * 16
    amp = 4 if fam in ("candy", "crystal") else 2   # (pass 6) the review's straight bands were Candy's and Crystal's
    wave = np.clip(np.round((EX.vnoise(bx + 0 * bz, bz + 0 * bx, 30.0, BODIES[island]["seed"] + 51) - 0.5) * 3 * amp),
                   -amp, amp)
    dep = (core_top - yrow)[None, :, None] + wave[:, None, :]          # depth below the core top, waved
    dep2 = np.clip(dep, 0, None)
    up = (yrow[None, :, None] - np.nan_to_num(bb, nan=0)[:, None, :])   # rows above the column's bottom
    if fam == "candy":
        # each tier one layer colour; the top 4 studs of every tier and the runs are icing; the drip cluster glass
        lay = np.floor(dep2 / 24).astype(int)
        for k, role in enumerate(CANDY_TIERS):
            g.fill(s & ((lay % len(CANDY_TIERS)) == k), role)
        g.fill(s & ((dep2 % 24) < 4) & (dep > 6), "grass")
        km = (kc == 5)[:, None, :]
        g.fill(s & km & (up < 60), "grass")
        g.fill(s & km & (up < 2), "grass.light")
        km = (kc == 6)[:, None, :]
        g.fill(s & km & (up < 130), "glass")
        g.fill(s & km & (up < 8), "glass.light")
        return
    lo = -1e9
    for end, role in RAMP[fam]:
        g.fill(s & (dep >= lo) & (dep < end), role)
        lo = end
    if fam == "meadow":
        lvl = (np.floor(dep2 / 8) % 3 == 2)
        for a, b in {"rock": "rock.shade", "stone.dark": "rock.dark", "rock.dark": "stone.dark"}.items():
            g.fill(s & lvl & g.is_(a), b)
        # moss streaks and root veins down the rock: 8-stud wide vertical runs keyed on island position
        cx4 = np.floor(wx / 8)[:, None, None].astype(int)
        cz4 = np.floor(wz / 8)[None, None, :].astype(int)
        h = noise.hash3(cx4 + 0 * cz4, 0 * cx4 + 0 * cz4, cz4 + 0 * cx4, BODIES[island]["seed"] + 61)
        ln = noise.hash3(cx4 + 0 * cz4, 1 + 0 * cx4 + 0 * cz4, cz4 + 0 * cx4, BODIES[island]["seed"] + 62)
        topd = (np.nan_to_num(core_top - tb, nan=0))[:, None, :]                  # column top's depth
        g.fill(s & (h < 0.14) & (dep < topd + 10 + 40 * ln) & ~g.is_("soil"), "leaf.shade")
        g.fill(s & (h > 0.9) & (dep > topd + 6) & (dep < topd + 30 + 90 * ln), "bark.dark")
        # earth at the very tips, roots in bark
        g.fill(s & (up < 5) & (dep > 0.7 * BODIES[island]["depth"]), "soil.dark")
        km = (kc == 2)[:, None, :]
        g.fill(s & km & (up < 110), "bark.dark")
        g.fill(s & km & (up < 3) & (gc % 2 == 1)[:, None, :], "bark.light")
        g.fill(s & km & (up < 3) & (gc % 2 == 0)[:, None, :], "bark")
    elif fam == "storm":
        # basalt columns: alternate column colours (by column), darker lower; keels slate with dark crests
        alt = (kc == 3)[:, None, :]
        g.fill(s & alt & (dep > 24), "stone.dark")
        g.fill(s & (up < 3), "rock.dark.dark")
        km = (kc == 5)[:, None, :]
        g.fill(s & km & (up < 60), "stone.dark")
        g.fill(s & km & (up < 4), "rock.dark.dark")
    elif fam in ("crystal", "hub"):
        lvl = (np.floor(dep2 / 8) % 3 == 2)
        for a, b in {"rock.shade": "rock.dark", "rock.dark": "rock.shade", "rock.dark.dark": "rock.dark"}.items():
            g.fill(s & lvl & g.is_(a), b)


def cell_dims(island, i, j):
    """(W, D): a cell reaches two studs past its +x / +z seam (pass 6): that strip, a stud inside the neighbour's
    rock top and bottom, backs the seam (2 studs, so the pivot stays on whole studs), so no hairline of sky shows between the two meshes."""
    n, cs = BODIES[island]["cells"], cell_size(island)
    return cs + (2 if i < n - 1 else 0), cs + (2 if j < n - 1 else 0)   # 2: integer pivots


def build_cell(g, ctx, island, i, j):
    top, bot, kind, tag, tipd, tier, extra, ybase, H = body(island)
    cs = cell_size(island)
    W0, D0 = cell_dims(island, i, j)
    sl = (slice(i * cs, i * cs + W0), slice(j * cs, j * cs + D0))
    W, Hg, D = g.shape
    assert (W, D, Hg) == (W0, D0, H), (g.shape, W0, D0, H)
    yrow = ybase + np.arange(H) + 0.5
    tb, bb = top[sl].copy(), bot[sl].copy()
    strip = np.zeros((W, D), bool)
    strip[cs:, :] = True
    strip[:, cs:] = True
    tb[strip] -= 1.0
    bb[strip] += 1.0
    ok = ~np.isnan(tb)
    sol = ok[:, None, :] & (yrow[None, :, None] < np.nan_to_num(tb, nan=-1e9)[:, None, :]) & \
        (yrow[None, :, None] > np.nan_to_num(bb, nan=1e9)[:, None, :])
    g.fill(sol, "rock")
    x0 = BODIES[island]["x0"]
    paint(g, island, tb, bb, kind[sl], tag[sl], x0 + i * cs + np.arange(W) + 0.5, x0 + j * cs + np.arange(D) + 0.5,
          ybase)
    if extra:
        # crystals: leaning octagonal spikes from inside the rock, drawn in this cell's frame (cell-local x, z)
        x0 = BODIES[island]["x0"] + i * cs
        z0 = BODIES[island]["x0"] + j * cs
        cry = np.zeros(g.shape, bool)
        tipm = np.zeros(g.shape, bool)
        for (x, z, ytop, L, r0, lean, sd, big) in extra:
            if x + r0 + abs(lean[0]) * L + 2 < x0 or x - r0 - abs(lean[0]) * L - 2 > x0 + cs:
                continue
            if z + r0 + abs(lean[1]) * L + 2 < z0 or z - r0 - abs(lean[1]) * L - 2 > z0 + cs:
                continue
            m = np.zeros(g.shape, bool)
            EX.spike(m, x - x0, z - z0, min(H - 1, int(round(ytop - ybase))), int(L), r0, np.random.default_rng(sd),
                     wobble=0.0, lean=lean, band=8, ledge=0.0, q=2)
            cry |= m
            yy = np.arange(H)[None, :, None]
            lowest = int(round(ytop - ybase)) - int(L)
            tipm |= m & (yy < lowest + max(6, int(L * 0.18)))
        g.fill(cry, "glass.dark")
        g.fill(tipm, "glass")
        g.fill(tipm & (np.arange(H)[None, :, None] < (np.argmax(tipm.any(axis=(0, 2))) + 3)), "glass.light")


def body_kit(island, i, j):
    return f"T_Rock_Body_{island}_R{j}C{i}"


def body_layout(island):
    """[(KitId, x, y, z)]: island-local pivots (cell centre, grid bottom) of every body cell, yaw 0."""
    b = BODIES[island]
    cs = cell_size(island)
    yb = y_base(island)
    return [(body_kit(island, i, j), b["x0"] + cs * i + cell_dims(island, i, j)[0] / 2, yb,
             b["x0"] + cs * j + cell_dims(island, i, j)[1] / 2)
            for j in range(b["cells"]) for i in range(b["cells"])]


def closed(island, i, j):
    n = BODIES[island]["cells"]
    out = ["+y"]
    out += ["-x"] if i > 0 else []
    out += ["+x"] if i < n - 1 else []
    out += ["-z"] if j > 0 else []
    out += ["+z"] if j < n - 1 else []
    return out


DEF = '''"""Island body cell {kid}: cell ({i}, {j}) of {island}'s deep rock body ({family}; _underside_body.py). Hung at
yaw 0 by compose/exterior.under_layout (hub: hub.py rock_edge)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_body as U

META = {{
    "name": "{kid}", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "{isl}",
    "palettes": {pals}, "voxel": 1.0, "size": ({W}, {H}, {D}), "budget": 10000,
    "texture": "shared", "collision": "none",
    "closed": {closed},
}}


def build(g, ctx):
    U.build_cell(g, ctx, "{island}", {i}, {j})
'''


def write_defs():
    """python3 tools/voxel/defs/terrain/exterior/_underside_body.py: writes the T_Rock_Body_* defs (sizes need the
    island layouts: rerun after a rim height or core_top change)."""
    n = 0
    for island, b in BODIES.items():
        fam = b["family"]
        pals = '["hub"]' if fam == "hub" else f"U.EX.island_palettes({fam!r})"
        for j in range(b["cells"]):
            for i in range(b["cells"]):
                kid = body_kit(island, i, j)
                src = DEF.format(kid=kid, i=i, j=j, island=island, family=fam, isl="any" if fam == "hub" else fam,
                                 pals=pals, W=cell_dims(island, i, j)[0], D=cell_dims(island, i, j)[1],
                                 H=grid_height(island), closed=closed(island, i, j))
                with open(os.path.join(_HERE, kid + ".py"), "w") as fh:
                    fh.write(src)
                n += 1
    print(n, "body defs")


if __name__ == "__main__":
    write_defs()
