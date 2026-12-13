"""Helpers for the terrain and sky defs (generic, kept out of the shared voxkit).

Terrain is authored on a COARSE grid where one voxel is 1 stud (the spec's T tier: ground, cliffs, undersides) and then
upscaled by 2 onto the kit's 0.5-stud grid. Geometry is therefore chunky and on the 1-stud lattice, while colour
detail (flecks, strata dithering, flowers) is painted on the fine grid, which costs no triangles.
"""
from __future__ import annotations

import numpy as np

from voxkit import noise
from voxkit.grid import VoxelGrid

Q = 2  # fine voxels per coarse voxel


def coarse_grid(g: VoxelGrid, seed_off: int = 1000, q: int = Q) -> VoxelGrid:
    """A coarse grid (q fine voxels per voxel; default 1 stud) for the same footprint as fine grid g."""
    assert g.W % q == 0 and g.H % q == 0 and g.D % q == 0, g.shape
    return VoxelGrid(g.W // q, g.H // q, g.D // q, seed=g.seed + seed_off)


def upscale(c: VoxelGrid, g: VoxelGrid, q: int = Q):
    """Copy coarse grid c into fine grid g (every coarse voxel becomes q x q x q fine voxels), roles by name."""
    up = np.repeat(np.repeat(np.repeat(c.data, q, 0), q, 1), q, 2)
    out = np.zeros_like(up)
    for i, name in enumerate(c.roles[1:], start=1):
        out[up == i] = g.role(name)
    g.data[:] = out


GRASS = ("grass", "grass.light", "grass.shade")


def jitter_depth(g: VoxelGrid, amt: float = 1.0, seed: int = 0):
    """Per-voxel integer offset in -1..1 used to dither band edges so strata read as rock, not stripes."""
    r = noise.hash3(g.X, g.Y, g.Z, g.seed + 777 + seed)
    return np.round((r - 0.5) * 2 * amt).astype(int)


def strata_from_top(g: VoxelGrid, top: int, bands, exclude=GRASS, under=None, dither=0.75, seed=0, wander=None):
    """Repaint solid (non-grass) cells by depth below fine row `top` (exclusive top face).
    bands = [(depth_end_fine, role), ...] top-down; the last role runs to the bottom. Edges are dithered by +-1 fine voxel."""
    depth = (top - 1 - g.Y) + jitter_depth(g, dither, seed)
    if wander is not None:  # (W, D) integer offsets: band edges drift along the wall instead of running dead level
        depth = depth + wander[:, None, :]
    m = g.solid & ~g.is_any(*exclude)
    if under is not None:
        m &= g.is_any(*under)
    lo = -10 ** 6
    for end, role in bands[:-1]:
        g.fill(m & (depth >= lo) & (depth < end), role)
        lo = end
    g.fill(m & (depth >= lo), bands[-1][1])


def strata_from_bottom(g: VoxelGrid, bottom: int, bands, exclude=GRASS, dither=1.0, seed=0):
    """Like strata_from_top but measured up from fine row `bottom`; bands = [(height_end_fine, role), ...] bottom-up."""
    h = (g.Y - bottom) + jitter_depth(g, dither, seed)
    m = g.solid & ~g.is_any(*exclude)
    lo = -10 ** 6
    for end, role in bands[:-1]:
        g.fill(m & (h >= lo) & (h < end), role)
        lo = end
    g.fill(m & (h >= lo), bands[-1][1])


def grass_flecks(g: VoxelGrid, period: int | None = None, light=0.62, shade=0.76, seed=0, speck=0.015):
    """Large soft grass tone patches plus a few single flecks, on the grass cap only (colour only, no geometry)."""
    cap = g.is_("grass")
    g.patches(cap, "grass.light", scale=12, threshold=light, period=period, seed=seed)
    g.patches(cap & g.is_("grass"), "grass.shade", scale=16, threshold=shade, period=period, seed=seed + 5)
    g.speckle(g.is_("grass"), "grass.light", speck, seed=seed + 2)


def rock_flecks(g: VoxelGrid, seed=0):
    g.speckle(g.is_("rock"), "rock.shade", 0.05, seed=seed)
    g.speckle(g.is_("stone"), "stone.light", 0.07, seed=seed + 2)
    g.speckle(g.is_("soil"), "soil.shade", 0.08, seed=seed + 3)


def top_faces_light(g: VoxelGrid, roles=("rock", "stone", "soil"), chance=0.25, seed=0):
    """Highlight the upward-facing step ledges so stepped faces catch light (colour only)."""
    t = g.exposed_top()
    for r in roles:
        g.speckle(t & g.is_(r), r + ".light", chance, seed=seed)


def stepped_profile(H: int, depth: int, pmax: int, foot: int = 2, lip: int = 2, mono: bool = False):
    """Face offset P[t] (studs back from the front line) for t = 0 (top) .. H-1: a flush grass lip, then the face steps
    back one stud at a time, then (cliffs) a plinth foot steps forward again. mono=True keeps it receding (island rim)."""
    P = np.zeros(H, int)
    mid = list(range(lip, H - foot))
    m = max(1, len(mid))
    for i, t in enumerate(mid):
        P[t] = 1 + int(round(i * (pmax - 1) / max(1, m - 1)))
    if foot:
        for k, t in enumerate(range(H - foot, H)):
            P[t] = P[H - foot - 1] if mono else max(0, P[H - foot - 1] - 2 * (k + 1))
    return np.minimum(P, depth - 1)


def ledge_mod(W: int, H: int, seed: int, p_notch=0.18, p_bulge=0.10, lip=2, foot=2, seg=(2, 4), margin=1):
    """-1/0/+1 per (x, t): chunky notches (+1, face set back) and bulges (-1) in runs of 2 to 4 studs. Rows copy the row
    above half the time so ledges stack into plausible rock, not noise. Zero on the lip and foot rows and within
    `margin` of the tile ends, so neighbouring tiles meet exactly."""
    rng = np.random.default_rng(seed)
    m = np.zeros((W, H), int)
    prev = None
    for t in range(lip, H - foot):
        if prev is not None and rng.random() < 0.5:
            m[:, t] = prev
            continue
        x = margin
        while x < W - margin:
            w = int(rng.integers(seg[0], seg[1] + 1))
            r = rng.random()
            v = 1 if r < p_notch else (-1 if r > 1 - p_bulge else 0)
            m[x:min(x + w, W - margin), t] = v
            x += w
        prev = m[:, t].copy()
    return m


def periodic_1d(n: int, scale: float, seed: int) -> np.ndarray:
    """Smooth wrapped 1D noise in [0,1] of length n (period n), so index 0 continues from index n-1."""
    return noise.value2d(n, 1, scale, seed, period=n)[:, 0]


def grass_top_and_drips(c: VoxelGrid, top_y: int, drip: int, chance: float, seed: int, role: str = "grass"):
    """Grass on the topmost layer (y == top_y) and sheets of grass dripping down the exposed faces beneath it.
    Drip length is per column along the face (wrapped), so drips run as chunky runs like icing."""
    W, H, D = c.shape
    solid = c.solid
    top = c.exposed_top() & (c.Y == top_y)
    cap = top.copy()
    if drip:
        lx = periodic_1d(W, 3.0, seed + 3) * 0.75 + noise.hash3(np.arange(W), 0 * np.arange(W), 0 * np.arange(W), seed + 4) * 0.25
        lz = periodic_1d(D, 3.0, seed + 5) * 0.75 + noise.hash3(np.arange(D), 0 * np.arange(D), 1 + 0 * np.arange(D), seed + 6) * 0.25

        def length(v):
            return np.where(v > 1 - chance, np.round((v - (1 - chance)) / max(chance, 1e-6) * drip + 0.5), 0).astype(int)

        Lx, Lz = length(lx), length(lz)
        s = solid
        ez = np.zeros(c.shape, bool)  # exposed to a z neighbour
        ex = np.zeros(c.shape, bool)
        ez[:, :, 1:] |= ~s[:, :, :-1]
        ez[:, :, :-1] |= ~s[:, :, 1:]
        ex[1:, :, :] |= ~s[:-1, :, :]
        ex[:-1, :, :] |= ~s[1:, :, :]
        k = top_y - c.Y  # rows below the top layer
        m = solid & (k >= 1) & ((ez & (k <= Lx[:, None, None])) | (ex & (k <= Lz[None, None, :])))
        cap |= m
    c.fill(cap, role)
    return cap


# ---------------------------------------------------------------------------------------------------------------------
# Wall pieces: cliffs (between levels) and the island rim share one construction, so corners join straights exactly.
# Coordinates are coarse (1 stud). -Z is the face side of a straight. P[t] is the face offset at t rows below the top.
# ---------------------------------------------------------------------------------------------------------------------

def _face_offset(W, H, D, P, mod):
    """F[x, y] = face z at column x and height y (y up)."""
    t = H - 1 - np.arange(H)
    F = np.broadcast_to(P[t][None, :], (W, H)).astype(int).copy()
    if mod is not None:
        F = F + mod[:, t]
    return np.clip(F, 0, D - 1)


def solid_straight(W, H, D, P, mod=None):
    F = _face_offset(W, H, D, P, mod)
    Z = np.arange(D)[None, None, :]
    return Z >= F[:, :, None]


def solid_outer(W, H, D, P, modx=None, modz=None, chamfer=0, anchor=None):
    """Convex corner at x = z = 0: faces on -Z and -X. modx runs along x (the -Z face), modz along z (the -X face)."""
    Fz = _face_offset(W, H, D, P, modx)  # (x, y)
    Fx = _face_offset(D, H, W, P, modz)  # (z, y)
    X = np.arange(W)[:, None, None]
    Z = np.arange(D)[None, None, :]
    Fxz = Fx.T  # (y, z)
    s = (Z >= Fz[:, :, None]) & (X >= Fxz[None, :, :])
    if chamfer:
        Pf = P[H - 1 - np.arange(H)]  # per y
        dx = X - Pf[None, :, None]
        dz = Z - Pf[None, :, None]
        s &= ~((dx >= 0) & (dz >= 0) & (dx + dz < chamfer))
    return s


def solid_inner_rim(W, H, D, P):
    """Concave rim corner, tile corner at (W, 0): straights join at x = W-1 (face -Z) and z = 0 (face +X)."""
    Pf = P[H - 1 - np.arange(H)]
    X = np.arange(W)[:, None, None]
    Z = np.arange(D)[None, None, :]
    void = (X > (W - 1 - Pf)[None, :, None]) & (Z < Pf[None, :, None])
    return ~void


def solid_inner_cliff(W, H, D, P, wd, vx, vz):
    """Concave cliff corner. Vertex of the notch at (vx, vz): wall A (face -Z, depth wd) runs +X from it, wall B (face +X)
    runs -Z from it. Only the two wall bands and the plateau corner they enclose are solid."""
    Pf = P[H - 1 - np.arange(H)][None, :, None]
    X = np.arange(W)[:, None, None]
    Z = np.arange(D)[None, None, :]
    left = X < vx
    a = (~left) & (Z >= vz + Pf)
    b = left & ((Z >= vz) | (X <= vx - 1 - Pf))
    return a | b


N_COURSES = {4: 1, 8: 2, 16: 3, 24: 3}
WALL_DEPTH = {4: 4, 8: 6, 16: 6, 24: 6}
COURSE_ROLES = {1: ["stone"], 2: ["stone", "rock"], 3: ["stone", "rock", "rock.shade"]}
VARIANT_ROUGH = {"A": dict(p_deeper=0.28, p_proud=0.22), "B": dict(p_deeper=0.40, p_proud=0.32)}


def wall_courses(H: int):
    """Row ranges (t from top) of the lip, the rock courses and the plinth foot for a wall of height H."""
    lip = 1 if H == 4 else 2
    foot = 1 if H == 4 else 2
    n = N_COURSES[H]
    rows = H - lip - foot
    hs = [rows // n] * n
    hs[-1] += rows - sum(hs)
    out, t = [], lip
    for h in hs:
        out.append((t, t + h))
        t += h
    return lip, foot, out


def canonical_faces(H: int):
    """Face offset per row t (no per-x variation): grass lip flush, each course steps back one stud, plinth foot flush."""
    depth = WALL_DEPTH[H]
    lip, foot, courses = wall_courses(H)
    P = np.zeros(H, int)
    for k, (a, b) in enumerate(courses):
        P[a:b] = min(1 + k * (2 if depth >= 6 else 1), depth - 3)
    return P


def course_faces(W: int, H: int, seed: int, p_deeper: float, p_proud: float, seg=(3, 6)):
    """Per-(x, t) face offsets: the canonical profile plus runs 3 to 6 studs wide that sit one stud deeper (a notch) or
    one stud proud (a buttress), chosen per course so each stratum has its own chunky outline. Ends stay canonical."""
    depth = WALL_DEPTH[H]
    P = canonical_faces(H)
    lip, foot, courses = wall_courses(H)
    F = np.broadcast_to(P[None, :], (W, H)).copy()
    rng = np.random.default_rng(seed)
    for k, (a, b) in enumerate(courses):
        base = P[a]
        x = 1
        while x < W - 1:
            w = int(rng.integers(seg[0], seg[1] + 1))
            r = rng.random()
            d = 0
            if r < p_deeper and base + 1 <= depth - 2:
                d = 1 + int(rng.random() < 0.4 and base + 2 <= depth - 2)
            elif r > 1 - p_proud and base >= 1:
                d = -1 - int(rng.random() < 0.4 and base >= 2)
            F[x:min(x + w, W - 1), a:b] = base + d
            x += w
    return F


def moss_drips(g: VoxelGrid, seed: int, chance=0.010, length=(2, 5)):
    """Thin moss streaks (grass.shade) hanging from exposed rock faces; colour only."""
    side = g.exposed_side() & g.is_any("rock", "stone", "rock.shade") & ~g.is_any(*GRASS)
    start = side & (noise.hash3(g.X, g.Y, g.Z, g.seed + 91 + seed) < chance)
    cur = start
    L = noise.hash3(g.X, 0 * g.Y, g.Z, g.seed + 93 + seed)
    ln = length[0] + np.floor(L * (length[1] - length[0] + 1)).astype(int)
    paint = start.copy()
    for i in range(1, length[1]):
        nxt = np.zeros(g.shape, bool)
        nxt[:, :-1, :] = cur[:, 1:, :]
        # the streak continues downwards while it is still on an exposed rock cell and shorter than its length
        cur = nxt & side
        grow = cur & (ln > i)
        paint |= grow
        cur = grow
    g.fill(paint, "grass.shade")


def finish_wall(g: VoxelGrid, c: VoxelGrid, H: int, drip: int, chance: float, seed: int, period=None, closed=()):
    lip, foot, courses = wall_courses(H)
    grass_top_and_drips(c, H - 1, drip, chance, seed)
    upscale(c, g)
    bevel(g, c, closed)
    roles = COURSE_ROLES[len(courses)]
    bands = [(2 * courses[0][0], "soil")]
    for (a, b), r in zip(courses, roles):
        bands.append((2 * b, r))
    bands.append((2 * H, "rock"))
    wander = np.round((noise.value2d(g.W, g.D, 7.0, g.seed + 61, period=g.W) - 0.5) * 3.2).astype(int)
    strata_from_top(g, 2 * H, bands, seed=seed, dither=0.75, wander=wander)
    rock_flecks(g, seed=seed)
    top_faces_light(g, seed=seed, chance=0.35)
    # plinth foot: dark rock, never the light stone that read as sand; a few mid-rock flecks only
    foot_m = g.solid & (g.Y < 2 * foot) & ~g.is_any(*GRASS)
    g.fill(foot_m, "rock.shade")
    g.speckle(foot_m & g.is_("rock.shade"), "rock", 0.18, seed=seed + 8)
    moss_drips(g, seed)
    grass_flecks(g, period=period, seed=seed)


def foot_rows(H):
    return wall_courses(H)[1]


def build_cliff(g: VoxelGrid, ctx, kind: str, H: int, closed=()):
    """Cliff or terrace wall of height H studs. kind: straight | outer | inner."""
    depth = WALL_DEPTH[H]
    P = canonical_faces(H)
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, Hc, D = c.shape
    seed = ctx.seed
    if kind == "straight":
        F = course_faces(W, Hc, seed, **VARIANT_ROUGH[var])
        t = Hc - 1 - np.arange(Hc)
        s = np.arange(D)[None, None, :] >= F[:, t][:, :, None]
    elif kind == "outer":
        s = solid_outer(W, Hc, D, P, chamfer=2 if var == "A" else 1)
    else:
        s = solid_inner_cliff(W, Hc, D, P, depth, depth, D - depth)
        if var == "B":
            # variant B: a stepped boulder tucked into the concave vertex, in the lower courses only
            Pf = P[Hc - 1 - np.arange(Hc)][None, :, None]
            X = np.arange(W)[:, None, None]
            Z = np.arange(D)[None, None, :]
            Y = np.arange(Hc)[None, :, None]
            low = (Y >= foot_rows(H)) & (Y < Hc - wall_courses(H)[0] - 1 - max(1, H // 4))
            s = s | (low & (X >= depth) & (X < depth + 2) & (Z >= D - depth + Pf - 2) & (Z < D - depth + Pf))
    c.fill(s, "rock")
    finish_wall(g, c, H, drip=3, chance=0.6, seed=seed, period=g.W,
                closed=("+x", "-x", "+z", "-z") if kind == "inner" else closed)


def bevel(g: VoxelGrid, c: VoxelGrid, closed=(), vertical=True, top=True, bottom=False, q: int = Q, bw: int = 1):
    """Stepped bevel on the fine grid: every convex edge of every coarse block loses its outer `bw` fine voxels (vertical
    edges) or rows (top edges), the pack's blocky-round look. Sides listed in `closed` count as solid, so nothing is chipped
    across a tile seam. Call after upscale()."""
    W, H, D = c.shape
    occ = np.zeros((W + 2, H + 2, D + 2), bool)
    occ[1:-1, 1:-1, 1:-1] = c.solid
    cl = set(closed)
    if "-x" in cl:
        occ[0, :, :] = True
    if "+x" in cl:
        occ[-1, :, :] = True
    if "-z" in cl:
        occ[:, :, 0] = True
    if "+z" in cl:
        occ[:, :, -1] = True
    if "-y" in cl:
        occ[:, 0, :] = True
    if "+y" in cl:
        occ[:, -1, :] = True

    def nb(dx, dy, dz):
        return occ[1 + dx:1 + dx + W, 1 + dy:1 + dy + H, 1 + dz:1 + dz + D]

    def rng_(v, sgn):  # fine index range along an axis for the outer bw voxels on side sgn
        return range(q * v + q - bw, q * v + q) if sgn > 0 else range(q * v, q * v + bw)

    def clear(xs, ys, zs, xr, yr, zr):
        for a in xr(xs):
            for b in yr(ys):
                for d in zr(zs):
                    g.data[a, b, d] = 0

    s = c.solid
    full = lambda v: [q * v + i for i in range(q)]  # noqa: E731  (unused helper kept simple)
    if vertical:
        for sx in (-1, 1):
            for sz in (-1, 1):
                E = s & ~nb(sx, 0, 0) & ~nb(0, 0, sz)
                xs, ys, zs = np.nonzero(E)
                for a in range(bw):
                    for d in range(bw):
                        for dy in range(q):
                            fx = q * xs + (q - 1 - a if sx > 0 else a)
                            fz = q * zs + (q - 1 - d if sz > 0 else d)
                            g.data[fx, q * ys + dy, fz] = 0
    if top:
        for sx in (-1, 1):
            E = s & ~nb(0, 1, 0) & ~nb(sx, 0, 0)
            xs, ys, zs = np.nonzero(E)
            for a in range(bw):
                for dz in range(q):
                    g.data[q * xs + (q - 1 - a if sx > 0 else a), q * ys + q - 1, q * zs + dz] = 0
        for sz in (-1, 1):
            E = s & ~nb(0, 1, 0) & ~nb(0, 0, sz)
            xs, ys, zs = np.nonzero(E)
            for a in range(bw):
                for dx in range(q):
                    g.data[q * xs + dx, q * ys + q - 1, q * zs + (q - 1 - a if sz > 0 else a)] = 0
    if bottom:
        for sx in (-1, 1):
            E = s & ~nb(0, -1, 0) & ~nb(sx, 0, 0)
            xs, ys, zs = np.nonzero(E)
            for a in range(bw):
                for dz in range(q):
                    g.data[q * xs + (q - 1 - a if sx > 0 else a), q * ys, q * zs + dz] = 0
        for sz in (-1, 1):
            E = s & ~nb(0, -1, 0) & ~nb(0, 0, sz)
            xs, ys, zs = np.nonzero(E)
            for a in range(bw):
                for dx in range(q):
                    g.data[q * xs + dx, q * ys, q * zs + (q - 1 - a if sz > 0 else a)] = 0



def carve_dips(g: VoxelGrid, top: int, rng, count: int, margin: int, sizes=((3, 3), (4, 3), (3, 4), (5, 3), (4, 4)),
               floor_role="grass"):
    """Micro-relief: shallow 1-voxel (half-stud) dips in the top layer, kept `margin` voxels off the tile border so
    neighbouring tiles meet flush. Geometry cost is a few quads each; the dip floor is a darker grass."""
    W, H, D = g.shape
    placed = []
    tries = 0
    while len(placed) < count and tries < 200:
        tries += 1
        sx, sz = sizes[int(rng.integers(0, len(sizes)))]
        x = int(rng.integers(margin, W - margin - sx))
        z = int(rng.integers(margin, D - margin - sz))
        if any(abs(x - px) < sx + pw + 2 and abs(z - pz) < sz + ph + 2 for px, pz, pw, ph in placed):
            continue
        placed.append((x, z, sx, sz))
        g.box(x, top - 1, z, x + sx, top, z + sz, None)
        g.box(x, top - 2, z, x + sx, top - 1, z + sz, floor_role)
    return placed


def paint_dots(g: VoxelGrid, rng, top: int, n: int, roles, margin=3):
    """A few single-voxel flowers / pebbles painted flush on the top layer (colour only, no geometry)."""
    W, H, D = g.shape
    for _ in range(n):
        x = int(rng.integers(margin, W - margin))
        z = int(rng.integers(margin, D - margin))
        y = top - 1
        while y > 0 and g.data[x, y, z] == 0:
            y -= 1
        g.set(x, y, z, roles[int(rng.integers(0, len(roles)))])


# ---- island rim (T_Ground_Edge_*) ------------------------------------------------------------------------------------
def build_ground(g: VoxelGrid, ctx, bumps=0, flowers=0, tone="mixed", clusters=0):
    """T_Ground_Flat body: soil under a 2-voxel grass cap on rows 0..8; rounded half-stud bumps (row 8) on the grass; layered
    soft patches; flower specks, some in small clusters. All patterns wrap at x and z so tiles join invisibly."""
    rng = ctx.rng
    W, H, D = g.shape
    g.box(0, 0, 0, W, 6, D, "soil")
    g.box(0, 6, 0, W, 8, D, "grass")
    g.box(0, 0, 0, W, 2, D, "soil.shade")
    # relief: rounded half-stud bumps, kept 4 voxels off the border
    placed = []
    tries = 0
    while len(placed) < bumps and tries < 100:
        tries += 1
        rx, rz = int(rng.integers(3, 6)), int(rng.integers(3, 6))
        cx, cz = int(rng.integers(5 + rx, W - 5 - rx)), int(rng.integers(5 + rz, D - 5 - rz))
        if any(abs(cx - a) < rx + ra + 3 and abs(cz - b) < rz + rb + 3 for a, b, ra, rb in placed):
            continue
        placed.append((cx, cz, rx, rz))
        m = ((g.X - cx) / (rx + 0.3)) ** 2 + ((g.Z - cz) / (rz + 0.3)) ** 2 <= 1.0
        g.fill(m & (g.Y == 8), "grass")
    top = g.exposed_top() & g.is_any("grass")
    per = g.W
    # value patches: a broad light layer, a smaller shade layer, plus tone-specific clover or extra light
    seed = ctx.seed % 97
    g.patches(top, "grass.light", scale=14, threshold={"light": 0.52, "shade": 0.68}.get(tone, 0.6), period=per, seed=seed)
    g.patches(top, "grass.shade", scale=18, threshold={"shade": 0.6, "light": 0.8}.get(tone, 0.72), period=per, seed=seed + 5)
    if tone == "clover":
        g.patches(top, "grass.shade", scale=6, threshold=0.66, period=per, seed=seed + 9)
    # bump tops catch the light
    for cx, cz, rx, rz in placed:
        m = ((g.X - cx) / (rx + 0.3)) ** 2 + ((g.Z - cz) / (rz + 0.3)) ** 2 <= 1.0
        g.paint(m & (g.Y == 8), "grass.light")
    g.speckle(top, "grass.light", 0.012, seed=seed + 2)
    from voxkit import shapes as _sh
    _sh.ground_decals(g, top, "grass.shade", "grass.light", seed=seed, worn_role="soil.light", cluster_roles=("flower_a", "flower_b"))
    # flowers: single specks, and a few clusters of 3 to 5
    pts = []
    for _ in range(flowers):
        pts.append((int(rng.integers(2, W - 2)), int(rng.integers(2, D - 2))))
    for _ in range(clusters):
        cx, cz = int(rng.integers(5, W - 5)), int(rng.integers(5, D - 5))
        for _ in range(int(rng.integers(3, 6))):
            pts.append((cx + int(rng.integers(-2, 3)), cz + int(rng.integers(-2, 3))))
    for i, (x, z) in enumerate(pts):
        y = 8 if g.data[x, 8, z] else 7
        g.set(x, y, z, "flower_a" if rng.random() < 0.55 else "flower_b")


RIM_H = 14
RIM_Q = np.array([0, 0, 1, 1, 2, 3, 3, 4, 5, 5, 6, 7, 8, 8])  # setback per row t; last two rows flush with an underside chunk wall
RIM_GROUPS = [(2, 5), (5, 8), (8, 12)]
# (x0, x1, setback), coarse studs on a 16-wide tile, kept inside 1..14 so the ends match: D one shallow bite, E two of 3 and 5, F a stepped bay 2, 4, 6, 4, 2
RIM_NOTCH = {"D": [(5, 10, 2)], "E": [(2, 6, 3), (9, 14, 5)],
             "F": [(2, 4, 2), (4, 6, 4), (6, 10, 6), (10, 12, 4), (12, 14, 2)]}
RIM_BANDS = [(8, "soil"), (18, "stone"), (24, "rock"), (28, "rock.shade")]


def rim_faces(W: int, seed: int, p_deeper=0.25, p_proud=0.2, seg=(3, 6)):
    """(W, RIM_H) face offsets: the canonical taper plus 3-to-6-stud runs one stud deeper or proud per row group."""
    F = np.broadcast_to(RIM_Q[None, :], (W, RIM_H)).copy()
    rng = np.random.default_rng(seed)
    for a, b in RIM_GROUPS:
        x = 1
        while x < W - 1:
            w = int(rng.integers(seg[0], seg[1] + 1))
            r = rng.random()
            d = 1 if r < p_deeper else (-1 if r > 1 - p_proud else 0)
            F[x:min(x + w, W - 1), a:b] = np.maximum(RIM_Q[a:b] + d, 0)
            x += w
    return F


def build_rim(g: VoxelGrid, ctx, kind: str, closed=()):
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, Hc, D = c.shape
    seed = ctx.seed
    if kind == "straight":
        rough = {"A": (0.22, 0.14), "B": (0.34, 0.24), "C": (0.18, 0.30), "D": (0.2, 0.1), "E": (0.2, 0.1),
                 "F": (0.15, 0.1)}[var]
        F = rim_faces(W, seed, *rough)
        # skyline variants D to F: the lip is bitten back 1 to 6 studs in runs (nprof, zero at both tile ends so the tiles
        # join), and the taper below follows it: a row's face is whichever is deeper, the notch or the canonical setback
        nprof = RIM_NOTCH.get(var)
        if nprof is not None:
            n = np.zeros(W, int)
            for x0, x1, depth in nprof:
                n[x0:x1] = depth
            F = np.maximum(F, n[:, None])
        t = Hc - 1 - np.arange(Hc)
        s = np.arange(D)[None, None, :] >= F[:, t][:, :, None]
    elif kind == "outer":
        s = solid_outer(W, Hc, D, RIM_Q, chamfer={"A": 3, "B": 5}[var])
    else:
        s = solid_inner_rim(W, Hc, D, RIM_Q)
        if var == "B":
            # variant B: a 2x2 stud rock fillet tucked into the notch's inner corner (kept off the tile boundaries)
            Pf = RIM_Q[Hc - 1 - np.arange(Hc)][None, :, None]
            X = np.arange(W)[:, None, None]
            Z = np.arange(D)[None, None, :]
            s = s | ((Pf >= 4) & (X >= W - Pf) & (X <= W - Pf + 1) & (Z >= Pf - 2) & (Z <= Pf - 1))
    c.fill(s, "rock")
    grass_top_and_drips(c, Hc - 1, 4, 0.62, seed)
    upscale(c, g)
    # an inner corner has land on all four sides, so nothing is chipped along any tile edge
    bevel(g, c, ("+x", "-x", "+z", "-z") if kind == "inner" else closed)
    if kind == "inner":
        g.data[g.W - 1, g.H - 1, 0] = 0  # the straight's lip chamfer ends here; match it at the concave vertex
    strata_from_top(g, 2 * Hc, RIM_BANDS, seed=seed, dither=0.75)
    rock_flecks(g, seed=seed)
    top_faces_light(g, seed=seed, chance=0.5)
    grass_flecks(g, period=g.W, seed=seed)



def build_stairs(g: VoxelGrid, ctx, rise: int, closed=()):
    """Stairs rising along +Z: `rise` steps of 1 stud rise and 2 stud run, 16 wide. Variant A is stone with grass trim
    down both edges; B is cobble-path treads between low stone kerbs."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, Hc, D = c.shape
    X = np.arange(W)[:, None, None]
    Y = np.arange(Hc)[None, :, None]
    Z = np.arange(D)[None, None, :]
    body = Y <= (Z // 2)
    s = np.broadcast_to(body, (W, Hc, D)).copy()
    if var == "B":
        # kerb: the outer two studs stand one stud proud of the treads (stepping with the stairs)
        kerb = ((X < 2) | (X >= W - 2)) & (Y <= (Z // 2) + 1)
        s |= kerb
    c.fill(s, "stone")
    upscale(c, g)
    top = g.exposed_top()
    FZ = g.Z % 4  # fine z within a 2-stud tread
    FX = g.X
    fy = g.Y
    tread_row = top
    riser = g.solid & (FZ == 0) & ~top | (g.solid & (FZ == 0) & top)
    g.paint(riser & (g.Y >= 0), "stone.shade")
    g.paint(tread_row & (FZ >= 1), "stone.light")
    g.paint(tread_row & (FZ >= 1) & (noise.hash3(g.X, g.Y, g.Z, g.seed + 3) < 0.25), "stone")
    # sides and underside read as rock courses
    side = g.solid & ((FX < 1) | (FX >= g.W - 1)) & ~top
    g.paint(side, "rock")
    if var == "A":
        edge = top & ((FX < 3) | (FX >= g.W - 3))
        g.paint(edge, "grass")
        g.speckle(edge, "grass.light", 0.2, seed=2)
    else:
        mid = top & (FX >= 5) & (FX < g.W - 5)
        cob = noise.hash3(g.X // 2, g.Y, g.Z // 2, g.seed + 9)
        g.paint(mid & (cob < 0.5), "path")
        g.paint(mid & (cob >= 0.5), "path.shade")
        g.paint(top & ((FX < 3) | (FX >= g.W - 3)), "stone.light")
    if var == "A":
        bevel(g, c, closed, vertical=False, top=True)


# ---- path overlays -------------------------------------------------------------------------------------------------
ARM_ROT = {"N": 0, "E": 1, "S": 2, "W": 3}  # N = -Z, E = +X, S = +Z, W = -X (quarter turns of the N arm)


def _arm_n(T: int, lo: int, hi: int, rng, wob: bool):
    """Mask (T, T) over (x, z) for an arm running to the -Z edge. Its edges wobble by one voxel away from the tile border."""
    m = np.zeros((T, T), bool)
    left = np.full(T, lo)
    right = np.full(T, hi)
    if wob:
        for z in range(4, lo, 1):  # inside the arm only (rows 4..lo-1)
            pass
        z = 3
        while z < lo + 2:
            w = int(rng.integers(2, 5))
            dl, dr = int(rng.integers(0, 2)), int(rng.integers(0, 2))
            left[z:z + w] = lo + dl
            right[z:z + w] = hi - dr
            z += w
    for z in range(0, lo):
        m[left[z]:right[z], z] = True
    return m


def path_mask(arms, T: int, var: str, seed: int):
    rng = np.random.default_rng(seed)
    lo, hi = 8, 24
    m = np.zeros((T, T), bool)
    m[lo:hi, lo:hi] = True
    for a in arms:
        arm = _arm_n(T, lo, hi, rng, wob=(var == "A"))
        m |= np.rot90(arm, ARM_ROT[a])  # rot90 on (x, z): quarter turns clockwise about the tile centre
    # junction corners: chamfer a free convex corner, fillet a concave one (two adjacent arms present)
    has = set(arms)
    corners = {(lo, lo): ("N", "W"), (hi - 1, lo): ("N", "E"), (lo, hi - 1): ("S", "W"), (hi - 1, hi - 1): ("S", "E")}
    ch = 4 if var == "A" else 3
    for (cx, cz), (a1, a2) in corners.items():
        sx = -1 if cx == lo else 1
        sz = -1 if cz == lo else 1
        if a1 not in has and a2 not in has:
            for dx in range(ch):
                for dz in range(ch):
                    if dx + dz < ch - 1 + (1 if var == "A" else 0):
                        m[cx + (dx if sx < 0 else -dx), cz + (dz if sz < 0 else -dz)] = False
        elif a1 in has and a2 in has:
            for dx in range(2):
                for dz in range(2):
                    if dx + dz < 2:
                        m[cx + sx * (1 + dx), cz + sz * (1 + dz)] = True
    return m


def build_path(g: VoxelGrid, ctx, arms):
    T = g.W
    var = ctx.params.get("variant", "A")
    m2 = path_mask(arms, T, var, ctx.seed)
    g.fill(m2[:, None, :], "path")
    X, Z = g.X[:, 0, :], g.Z[:, 0, :]
    surf = g.solid
    if var == "A":
        # offset-brick cobbles, 3 x 3 voxels (1.5 studs)
        row = Z // 3
        col = (X + (row % 2) * 1) // 3
        r = noise.hash3(col, row, np.zeros_like(col), ctx.seed + 9)[:, None, :]
        g.paint(surf & (r < 0.28), "path.light")
        g.paint(surf & (r >= 0.88), "stone")
        seam = (Z % 3 == 0)[:, None, :] & (noise.hash3(X, Z, 0 * X, ctx.seed + 5)[:, None, :] < 0.55)
        g.paint(surf & seam, "path.shade")
    else:
        # flagstones, 5 x 4 voxels, with a ring of lighter edge stones
        row = Z // 4
        col = (X + (row % 2) * 2) // 5
        r = noise.hash3(col, row, np.zeros_like(col), ctx.seed + 11)[:, None, :]
        g.paint(surf & (r < 0.3), "path.light")
        g.paint(surf & (r >= 0.85), "stone.light")
        seam = ((Z % 4 == 0) | ((X + (row % 2) * 2) % 5 == 0))[:, None, :] & (noise.hash3(X, Z, 0 * X, ctx.seed + 5)[:, None, :] < 0.5)
        g.paint(surf & seam, "path.shade")
    # edge: voxels whose 4-neighbour in the mask is empty
    e = np.zeros((T, T), bool)
    e[1:, :] |= ~m2[:-1, :]
    e[:-1, :] |= ~m2[1:, :]
    e[:, 1:] |= ~m2[:, :-1]
    e[:, :-1] |= ~m2[:, 1:]
    # tile borders are not edges (the path continues into the neighbour)
    e[0, :] = e[-1, :] = e[:, 0] = e[:, -1] = False
    edge = (m2 & e)[:, None, :]
    if var == "A":
        g.paint(edge, "path.shade")
    else:
        rr = noise.hash3(X // 2, Z // 2, 0 * X, ctx.seed + 21)[:, None, :]
        g.paint(edge & (rr < 0.5), "stone")
        g.paint(edge & (rr >= 0.5), "stone.light")


# ---- water: pond and stream pieces ---------------------------------------------------------------------------------
def dilate(m: np.ndarray, n: int) -> np.ndarray:
    """4-neighbour dilation by n voxels with the tile border treated as continuing (edge replicate)."""
    out = m.copy()
    for _ in range(n):
        p = np.pad(out, 1, mode="edge")
        out = p[1:-1, 1:-1] | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    return out


def build_water(g: VoxelGrid, ctx, wmask: np.ndarray, var: str):
    """Sunken water set on a 4-stud ground tile (fine grid 8 high): grass top at 8, a sand shelf at 6, a second shelf at
    4, a bed at 3, and a 1-stud translucent water layer filling to 5. wmask (T, T over x, z) is the water footprint."""
    T = g.W
    X, Y, Z = g.X, g.Y, g.Z
    ring1 = dilate(wmask, 2) & ~wmask
    ring2 = dilate(wmask, 4) & ~dilate(wmask, 2)
    if var == "B":
        # variant B: ragged shelf, one voxel wide here and there, so ponds do not look machine-cut
        r = noise.hash3(np.arange(T)[:, None] // 3, np.arange(T)[None, :] // 3, 0 * np.arange(T)[:, None], g.seed + 2) < 0.4
        ring2 = ring2 & ~(r & ~dilate(wmask, 3))  # trim the outer shelf row in places
    top = np.full((T, T), 8, int)
    top[ring2] = 6
    top[ring1] = 4
    top[wmask] = 3
    g.fill(Y < top[:, None, :], "soil")
    g.fill((Y < top[:, None, :]) & (Y >= top[:, None, :] - 2) & (top[:, None, :] == 8), "grass")
    for lvl, role in ((6, "path"), (4, "path.shade"), (3, "soil.shade")):
        sel = (top == lvl)[:, None, :] & (Y < lvl) & (Y >= lvl - 2)
        g.fill(sel, role)
    g.fill(((top == 6)[:, None, :]) & (Y == 5), "path")
    g.fill(((top == 4)[:, None, :]) & (Y == 3), "path.shade")
    # grass edge on the last land row before the bank
    bank = dilate(ring2 | ring1 | wmask, 1) & (top == 8)
    g.fill(bank[:, None, :] & (Y >= 6) & (Y < 8), "grass.shade")
    # the water layer
    wfill = (dilate(wmask, 2))[:, None, :] & (Y >= top[:, None, :]) & (Y < 5)
    g.fill(wfill, "water")
    g.speckle(g.is_("path"), "path.light", 0.2, seed=2)
    g.speckle(g.is_("soil.shade"), "soil", 0.15, seed=3)
    g.patches(g.is_("grass") & g.exposed_top(), "grass.light", scale=12, threshold=0.64, period=T, seed=ctx.seed % 50)
    return wmask


def pool_mask(kind: str, T: int, var: str):
    X = np.arange(T)[:, None]
    Z = np.arange(T)[None, :]
    if kind == "edge":      # bank on the -Z side, water runs along X
        return (Z >= 10) & (X >= 0)
    if kind == "corner":    # banks on -Z and -X; water rounded at its NW corner
        m = (X >= 10) & (Z >= 10)
        ch = 4 if var == "A" else 6
        dx, dz = X - 10, Z - 10
        return m & ~((dx >= 0) & (dz >= 0) & (dx + dz < ch))
    return np.ones((T, T), bool)


# ---- heightfield masses: island undersides, massif blocks, sky rocks ------------------------------------------------
def smoothstep(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def window(W: int, D: int, soft: float = 16.0) -> np.ndarray:
    """0 on the tile border rising to 1 `soft` studs in (Chebyshev distance), so a field built with it is seamless."""
    x = np.arange(W)[:, None]
    z = np.arange(D)[None, :]
    d = np.minimum(np.minimum(x, W - 1 - x), np.minimum(z, D - 1 - z)).astype(float)
    return smoothstep(d / soft)


def mound(W: int, D: int, seed: int, var: str, soft: float = 16.0) -> np.ndarray:
    """0..1 relief that is exactly 0 on the tile border. Variants A to D move the peak and set the ridge direction."""
    n = noise.value2d(W, D, 9.0, seed, octaves=2)
    cx, cz = {"A": (0.5, 0.5), "B": (0.35, 0.6), "C": (0.62, 0.4), "D": (0.5, 0.5)}[var]
    x = np.arange(W)[:, None] / (W - 1)
    z = np.arange(D)[None, :] / (D - 1)
    if var == "D":  # a ridge across the tile
        peak = np.exp(-(((z - 0.5) / 0.28) ** 2))
    else:
        peak = np.exp(-(((x - cx) / 0.34) ** 2 + ((z - cz) / 0.34) ** 2))
    s = (0.55 * peak + 0.45 * (n * 0.7 + 0.3)) * window(W, D, soft)
    return np.clip(s / max(s.max(), 1e-6), 0, 1)


def quantise(h: np.ndarray, base: int, step: int) -> np.ndarray:
    return base + (np.round((h - base) / step) * step).astype(int)


def hanging_tips(c: VoxelGrid, top_y: int, heights: np.ndarray, rng, count: int, margin: int, length=(4, 9)):
    """Add small stalactites below a hanging surface. heights[x, z] = surface depth in studs below top_y."""
    W, H, D = c.shape
    for _ in range(count):
        x = int(rng.integers(margin, W - margin))
        z = int(rng.integers(margin, D - margin))
        L = int(rng.integers(length[0], length[1] + 1))
        y_bot = top_y - heights[x, z]  # first solid row above surface
        for k in range(L):
            r = 1 if k < max(2, L // 3) else 0
            y = y_bot - 1 - k
            if y < 0:
                break
            c.box(x - r, y, z - r, x + r + 1, y + 1, z + r + 1, "rock")


def build_underside(g: VoxelGrid, ctx, depth: int):
    """Hanging underside chunk, 32 x 32 studs, `depth` studs deep. The outer wall is hb studs deep everywhere on the
    border, so equal-depth chunks join exactly; the interior rises into a contoured, stepped mound with stalactites."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, H, D = c.shape
    hb = {24: 8, 48: 16, 72: 24}[depth]
    step = {24: 3, 48: 4, 72: 6}[depth]
    s = mound(W, D, ctx.seed, var)
    h = quantise(hb + (depth - hb) * s, hb, step)
    h = np.clip(h, hb, depth)
    Y = np.arange(H)[None, :, None]
    c.fill(Y >= (H - h)[:, None, :], "rock")
    rng = np.random.default_rng(ctx.seed)
    hanging_tips(c, H, h, rng, count={"A": 4, "B": 5, "C": 3, "D": 5}[var], margin=5, length=(3, 4 + depth // 8))
    upscale(c, g)
    bevel(g, c, closed=("+y",), vertical=True, top=False, bottom=True)
    bands = [(8, "soil"), (22, "stone"), (2 * depth - 18, "rock"), (2 * depth, "rock.shade")]
    strata_from_top(g, 2 * depth, bands, seed=ctx.seed, dither=0.75)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)


def build_underside_tip(g: VoxelGrid, ctx):
    """Final stalactite: 16 x 16 studs at the top narrowing in stepped rings to a 1-stud point 40 studs down. Each ring is
    a chamfered square held for 2 to 4 rows, drifting a stud off-centre now and then so it hangs crooked, not turned."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, H, D = c.shape
    rng = np.random.default_rng(ctx.seed)
    prof = {"A": 1.0, "B": 0.65, "C": 1.5}[var]
    X = np.arange(W)[:, None, None]
    Z = np.arange(D)[None, None, :]
    ox = oz = 0
    y = H - 1
    while y >= 0:
        hold = int(rng.integers(2, 5))
        t = (H - 1 - y) / (H - 1)
        w = max(0, int(round(7.4 * (1 - t) ** prof)))  # half-width in studs
        if rng.random() < 0.5:
            ox = int(np.clip(ox + rng.integers(-1, 2), -1, 1))
        if rng.random() < 0.5:
            oz = int(np.clip(oz + rng.integers(-1, 2), -1, 1))
        for yy in range(max(0, y - hold + 1), y + 1):
            cx, cz = W // 2 + ox, D // 2 + oz
            lo_x, hi_x = cx - w - 1, cx + w + 1
            lo_z, hi_z = cz - w - 1, cz + w + 1
            sq = (X >= lo_x) & (X < hi_x) & (Z >= lo_z) & (Z < hi_z)
            if w >= 3:  # chamfer the corners
                ddx = np.minimum(X - lo_x, hi_x - 1 - X)
                ddz = np.minimum(Z - lo_z, hi_z - 1 - Z)
                sq = sq & ((ddx + ddz) >= 2)
            c.data[:, yy:yy + 1, :][sq.transpose(0, 1, 2)] = c.role("rock")
        y -= hold
    upscale(c, g)
    bevel(g, c, closed=("+y",), vertical=False, top=False, bottom=True)
    bands = [(10, "stone"), (2 * H - 26, "rock"), (2 * H, "rock.shade")]
    strata_from_top(g, 2 * H, bands, seed=ctx.seed, dither=0.75)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)


def _lumps(W, D, rng, k, spread=0.22):
    """k anisotropic, rotated gaussian lumps (positions kept off the border): irregular hills, not a concentric cone."""
    x = (np.arange(W)[:, None] + 0.5) / W
    z = (np.arange(D)[None, :] + 0.5) / D
    s = np.zeros((W, D))
    for i in range(k):
        cx, cz = rng.uniform(0.28, 0.72, 2)
        th = rng.uniform(0, np.pi)
        rx, rz = rng.uniform(0.17, 0.30), rng.uniform(0.10, 0.17)
        u = (x - cx) * np.cos(th) + (z - cz) * np.sin(th)
        v = -(x - cx) * np.sin(th) + (z - cz) * np.cos(th)
        s = np.maximum(s, rng.uniform(0.55, 1.0) * np.exp(-((u / rx) ** 2 + (v / rz) ** 2)))
    return s


def build_massif(g: VoxelGrid, ctx):
    """Central massif block, 32 x 32 x 32 studs. Irregular hills (rotated lumps, warped), terraces whose edges wander with
    noise so they never form concentric rings, a 1-stud slump on the downhill rims, and stone outcrops poking through the
    grass. Height is exactly hb on every border (14 for A, B and 22 for C, D), so same-class blocks join."""
    var = ctx.params.get("variant", "A")
    rng = np.random.default_rng(ctx.seed)
    c = coarse_grid(g)
    W, H, D = c.shape
    hb = {"A": 14, "B": 14, "C": 22, "D": 22}[var]
    top = 32
    # a few mesa-like rock masses (rounded, rotated, eroded edges) at different heights, each with a one or two step skirt
    # of different width, overlapping so the skyline is irregular and terraces never form concentric rings
    X = (np.arange(W)[:, None] + 0.5)
    Z = (np.arange(D)[None, :] + 0.5)
    nmass = {"A": 3, "B": 3, "C": 3, "D": 4}[var]
    h = np.full((W, D), hb, int)
    rough = noise.value2d(W, D, 6.0, ctx.seed + 11)
    for i in range(nmass):
        cx, cz = rng.uniform(0.3, 0.7) * W, rng.uniform(0.3, 0.7) * D
        th = rng.uniform(0, np.pi)
        rx, rz = rng.uniform(5.0, 8.5), rng.uniform(3.5, 6.0)
        topk = int(hb + (top - hb) * rng.uniform(0.55, 1.0) if i else top)
        u = (X - cx) * np.cos(th) + (Z - cz) * np.sin(th)
        v = -(X - cx) * np.sin(th) + (Z - cz) * np.cos(th)
        d = (np.abs(u / rx) ** 2.6 + np.abs(v / rz) ** 2.6) ** (1 / 2.6) * (1.0 + (rough - 0.5) * 0.45)
        sk1, sk2 = rng.uniform(1.25, 1.5), rng.uniform(1.6, 1.95)
        hk = np.where(d < 1, topk, np.where(d < sk1, topk - 4, np.where(d < sk2, topk - 8, 0)))
        h = np.maximum(h, hk)
    h = np.clip(h, hb, top)
    s = (h - hb) / max(1, top - hb)
    win = window(W, D, 6.0)
    h = np.where(win > 0.99, h, hb)
    # outcrops
    out = np.zeros((W, D), bool)
    add = np.zeros((W, D), int)
    tries = 0
    n_out = {"A": 2, "B": 2, "C": 3, "D": 3}[var]
    while n_out > 0 and tries < 200:
        tries += 1
        x0, z0 = rng.integers(8, W - 11), rng.integers(8, D - 11)
        if s[x0 + 1, z0 + 1] < 0.25:
            continue
        w, d = rng.integers(3, 5), rng.integers(3, 5)
        hh = int(rng.integers(2, 4))
        base = int(h[x0:x0 + w, z0:z0 + d].max())
        out[x0:x0 + w, z0:z0 + d] = True
        add[x0:x0 + w, z0:z0 + d] = base + hh - h[x0:x0 + w, z0:z0 + d]
        # a smaller second block on top for a stepped crown
        out[x0 + 1:x0 + w - 1, z0 + 1:z0 + d - 1] = True
        add[x0 + 1:x0 + w - 1, z0 + 1:z0 + d - 1] += 2
        n_out -= 1
    h2 = h + np.where(out, add, 0)
    Y = np.arange(H)[None, :, None]
    c.fill(Y < np.clip(h2, 1, H)[:, None, :], "rock")
    outm = out[:, None, :] & (Y >= h[:, None, :])
    c.fill(outm, "stone")
    c.grass_cap("grass", depth=1, drip=2, drip_chance=0.5, under=("rock",), period=W)
    upscale(c, g)
    bevel(g, c, closed=(), vertical=True, top=True)
    strata_from_bottom(g, 0, [(8, "rock.shade"), (24, "rock"), (44, "stone"), (64, "rock")], seed=ctx.seed, dither=0.9)
    rock_flecks(g, seed=ctx.seed)
    fine_out = np.repeat(np.repeat(np.repeat(outm, Q, 0), Q, 1), Q, 2)
    g.fill(fine_out & g.solid & ~g.is_any(*GRASS), "stone")
    top_faces_light(g, seed=ctx.seed, chance=0.3)
    grass_flecks(g, period=g.W, seed=ctx.seed)


# ---- sky: clouds and floating rocks ---------------------------------------------------------------------------------
def cloud_puffs(c: VoxelGrid, ctx, n: int, base_y: int = 0):
    """Fill coarse grid c with a row of overlapping spheres on a flat base: big in the middle, small at the ends, centres
    staggered in z so the top reads as separate domes. Clean spheres, no noise: the stepped silhouette is the look."""
    W, H, D = c.shape
    rng = np.random.default_rng(ctx.seed)
    xs = np.linspace(0.18, 0.82, n) * W + rng.uniform(-0.03, 0.03, n) * W
    mid = 1.0 - np.abs(np.linspace(-1, 1, n)) ** 1.5 * 0.5
    zsign = rng.permutation(np.where(np.arange(n) % 2 == 0, 1, -1))
    for i in range(n):
        r = (0.16 + float(rng.uniform(0, 0.06))) * W * mid[i] + 1.0
        rzv = min(D / 2 - 0.5, r * float(rng.uniform(0.9, 1.2)))
        ry = min((H - base_y) / 1.5, r * float(rng.uniform(0.85, 1.05)))
        cz = D / 2 + zsign[i] * float(rng.uniform(0.0, 0.14)) * D
        cy = base_y + ry * 0.5
        d2 = ((c.X + 0.5 - xs[i]) / r) ** 2 + ((c.Y + 0.5 - cy) / ry) ** 2 + ((c.Z + 0.5 - cz) / rzv) ** 2
        c.fill((d2 <= 1.0) & (c.Y >= base_y), "cloud")


def build_cloud(g: VoxelGrid, ctx, n: int, side_bevel: bool, q: int = 2):
    """K_Cloud: flat-bottomed row of stepped spheres. Roles come from palettes v3: `cloud` body with a `cloud.light` top
    and a `cloud_grey` underside; variants E and F are the overcast cut (`cloud_grey` body, `cloud_dark` underside)."""
    var = ctx.params.get("variant", "A")
    grey = var in ("E", "F")
    c = coarse_grid(g, q=q)
    cloud_puffs(c, ctx, n)
    upscale(c, g, q)
    bevel(g, c, closed=(), vertical=side_bevel, top=True, bottom=False, q=q, bw=q // 2)
    body, under = ("cloud_grey", "cloud_dark") if grey else ("cloud", "cloud_grey")
    solid = g.solid
    g.paint(solid, body)
    g.paint(solid & (g.Y < 2), under)
    g.paint(solid & (g.Y == 2) & (noise.hash3(g.X, g.Y, g.Z, g.seed + 3) < 0.5), under)
    g.patches(g.exposed_top() & g.is_(body), body + ".light", scale=8, threshold=0.6, seed=2)


def build_skyrock(g: VoxelGrid, ctx, R: float, Hs: int, hold: int = 3):
    """K_SkyRock: a floating islet: grass-capped, stepped inverted cone (radius R at the top), strata, hanging point."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, H, D = c.shape
    prof = {"A": 1.0, "B": 0.7, "C": 1.5, "D": 1.0}[var]
    ovl = {"A": 1.0, "B": 0.85, "C": 1.0, "D": 0.72}[var]
    lean = {"A": 0.0, "B": 0.6, "C": -0.6, "D": 0.0}[var]
    X = np.arange(W)[:, None, None] + 0.5 - W / 2
    Z = np.arange(D)[None, None, :] + 0.5 - D / 2
    y = H - 1
    while y >= 0:
        t = (H - 1 - y) / max(1, H - 1)
        r = R if t < 0.1 else R * (1 - t ** prof) ** 0.8
        r = np.floor(r + 0.5)
        for yy in range(max(0, y - hold + 1), y + 1):
            ox = np.round(lean * t * R * 0.5)
            rr = max(r, 0.7)
            m = (((X - ox) / rr) ** 2 + (Z / (rr * ovl)) ** 2) <= 1.0
            c.data[:, yy:yy + 1, :][m] = c.role("rock")
        y -= hold
    c.grass_cap("grass", depth=1, drip=2, drip_chance=0.6)
    upscale(c, g)
    bevel(g, c, closed=(), vertical=False, top=True, bottom=False)
    strata_from_top(g, 2 * H, [(8, "soil"), (2 * H - 14, "stone"), (2 * H - 6, "rock"), (2 * H, "rock.shade")], seed=ctx.seed, dither=0.75)
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)
    grass_flecks(g, seed=ctx.seed)


# ---- v2: slopes, cave mouth, rock arch, stepping islets ---------------------------------------------------------------
SLOPE_BASE = 8  # fine rows: the walkable top of T_Ground_Flat (4 studs); a slope starts flush with it


def build_slope(g: VoxelGrid, ctx, rise: int, kind: str):
    """Grass slope tile 16 x 16 studs. The low edge is flush with the ground tile (4 studs); the surface climbs `rise` studs
    over 16 (rise 8 is 1:2, rise 4 is 1:4) in 1-stud steps, which the physics collider smooths into a wedge. kind:
      straight   rises along +Z
      outer      hill corner: low on -X and -Z, ramps on +X and +Z      h = floor(rise * min(x, z) / 16)
      inner      valley corner: ramps on -X and -Z, high on +X and +Z   h = floor(rise * max(x, z) / 16)
    so a corner's ramp edges carry exactly the straight's profile and tiles join. Variant B wobbles the step lines in the
    interior and scatters stones."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, Hc, D = c.shape
    L = W
    x = np.arange(W)[:, None]
    z = np.arange(D)[None, :]
    base = SLOPE_BASE // Q
    if kind == "straight":
        a = z + 1 + 0 * x
    elif kind == "outer":
        a = np.minimum(x + 1, z + 1)
    else:
        a = np.maximum(x + 1, z + 1)
    a = a.astype(float)
    if var == "B":
        rng = np.random.default_rng(ctx.seed)
        j = np.zeros(W)
        xx = 2
        while xx < W - 2:
            w = int(rng.integers(3, 6))
            j[xx:xx + w] = rng.integers(-1, 2)
            xx += w
        interior = (z >= 1) & (z <= D - 2) & (x >= 1) & (x <= W - 2)
        a = a + np.where(interior, j[:, None], 0)
    h = base + np.floor(rise * a / L).astype(int)
    h = np.clip(h, base, base + rise)
    Y = np.arange(Hc)[None, :, None]
    c.fill(Y < h[:, None, :], "soil")
    c.grass_cap("grass", depth=1, drip=2, drip_chance=0.3, under=("soil",), period=W)
    upscale(c, g)
    caps = tuple(ctx.params.get("caps", ()))  # end-cap variants: those sides are finished faces, not closed
    base_closed = ("-x", "+x") if kind == "straight" else ("+x", "+z") if kind == "outer" else ("-x", "-z")
    bevel(g, c, closed=tuple(s_ for s_ in base_closed if s_ not in caps), vertical=bool(caps), top=True)
    strata_from_top(g, 2 * (base + rise), [(6, "soil"), (2 * rise + 16, "stone"), (10 ** 4, "rock")], exclude=GRASS, dither=0.75, seed=ctx.seed)
    g.fill(g.solid & (g.Y < 2) & ~g.is_any(*GRASS), "soil.shade")
    rock_flecks(g, seed=ctx.seed)
    seed = ctx.seed % 97
    top = g.exposed_top() & g.is_("grass")
    g.patches(top, "grass.light", scale=12, threshold=0.58, seed=seed)
    g.patches(top, "grass.shade", scale=15, threshold=0.74, seed=seed + 5)
    g.speckle(top, "grass.light", 0.012, seed=seed + 2)
    if var == "B":
        g.speckle(top, "stone", 0.012, seed=seed + 7)
    else:
        g.speckle(top, "flower_a", 0.004, seed=seed + 8)
        g.speckle(top, "flower_b", 0.004, seed=seed + 9)


def build_cave_mouth(g: VoxelGrid, ctx, H: int):
    """A cliff straight with an arched cave mouth cut into the face: a stepped arch of stone voussoirs around a dark
    recess. Same canonical wall as T_Cliff_Straight, so it joins the straights either side. Variant B is off-centre
    with fallen rock at the foot."""
    var = ctx.params.get("variant", "A")
    depth = WALL_DEPTH[H]
    P = canonical_faces(H)
    c = coarse_grid(g)
    W, Hc, D = c.shape
    rng = np.random.default_rng(ctx.seed)
    F = course_faces(W, Hc, ctx.seed, **VARIANT_ROUGH[var])
    t = Hc - 1 - np.arange(Hc)
    s = np.arange(D)[None, None, :] >= F[:, t][:, :, None]
    # the arch: a stepped round-top opening, 7 studs wide and 7 high, 4 studs deep
    cx = W // 2 if var == "A" else W // 2 - 4
    half = [3, 3, 3, 3, 3, 2, 2, 1]  # half-width per row above the cliff foot (row 2 upwards), a stepped dome
    foot = wall_courses(H)[1]
    cav = np.zeros((W, Hc, D), bool)
    for i, hw in enumerate(half):
        y = foot + i
        if y < Hc - 3:
            front = 0
            cav[cx - hw:cx + hw + 1, y, front:D - 1] = True
    cav &= s
    frame = np.zeros((W, Hc, D), bool)
    for i, hw in enumerate(half):
        y = foot + i
        frame[cx - hw - 1:cx + hw + 2, y, :] |= True
    frame[cx - 2:cx + 3, foot + len(half), :] = True
    frame[cx - 1:cx + 2, foot + len(half) + 1, :] = True
    frame &= s & ~cav
    # a low sill step at the mouth
    c.fill(s & ~cav, "rock")
    finish_wall(g, c, H, drip=3, chance=0.6, seed=ctx.seed, period=g.W, closed=("+x", "-x", "+z"))
    up = lambda m: np.repeat(np.repeat(np.repeat(m, Q, 0), Q, 1), Q, 2)
    fcav = up(cav)
    # dilate the cavity one fine voxel to find the recess lining
    d = fcav.copy()
    for ax in (0, 1, 2):
        for sh in (-1, 1):
            d |= np.roll(fcav, sh, axis=ax)
    ring = d & g.solid
    g.fill(up(frame) & g.solid & ~g.is_any(*GRASS), "stone")
    g.speckle(up(frame) & g.is_("stone"), "stone.light", 0.18, seed=3)
    g.fill(ring, "rock.shade")
    back = np.roll(fcav, 1, axis=2) & ~fcav & g.solid
    g.fill(back, "ink")
    if var == "B":
        # fallen rocks at the foot, outside the mouth: two chunky blocks sitting on the plinth
        for bx, bw, bh in ((cx + 5, 3, 2), (cx + 8, 2, 1)):
            z0 = int(F[min(bx, W - 2), t[foot]]) - 1
            c2 = np.zeros((W, Hc, D), bool)
            c2[bx:bx + bw, foot - 1:foot - 1 + bh + 1, max(0, z0 - 1):z0] = False
        g.speckle(g.exposed_top() & g.is_any("rock", "stone"), "stone.light", 0.1, seed=5)


def build_arch_bridge(g: VoxelGrid, ctx):
    """Natural rock arch: 32 studs long (X), 8 wide, deck 12 studs up (flush with a Cliff_H8 top). Piers 4 studs deep at each
    end carry a stepped elliptical arch; the deck is grass over 3 studs of rock at the crown, with a hanging fringe and
    stalactite chips on the soffit. Variant B shifts the crown and ragged-edges the soffit."""
    var = ctx.params.get("variant", "A")
    c = coarse_grid(g)
    W, Hc, D = c.shape
    rng = np.random.default_rng(ctx.seed)
    X = np.arange(W)[:, None, None] + 0.5
    Y = np.arange(Hc)[None, :, None] + 0.5
    Z = np.arange(D)[None, None, :] + 0.5
    cx = W / 2 + (0 if var == "A" else -2.0)
    rx, ry = (11.5, 8.5) if var == "A" else (12.0, 8.0)
    arch = ((X - cx) / rx) ** 2 + (Y / ry) ** 2 < 1.0
    solid = np.broadcast_to(~arch, (W, Hc, D)).copy()
    # slim the deck sides: an irregular outer skin one stud in on the soffit, in runs
    edge = (Z < 1) | (Z > D - 1)
    soffit = ~arch & (Y < Hc - 1) & (np.abs(X - cx) < rx + 1)
    nz = noise.hash3(c.X // 2, 0 * c.Y, c.Z, ctx.seed + 4)
    solid &= ~(edge & soffit & (nz < 0.45) & (Y > 3))
    # piers get a splayed foot one stud wider at the base
    c.fill(solid, "rock")
    # hanging stalactite chips on the soffit centre
    for _ in range(4):
        sx = int(rng.integers(int(cx) - 6, int(cx) + 6))
        sz = int(rng.integers(1, D - 1))
        top = int(ry * np.sqrt(max(0.0, 1 - ((sx + 0.5 - cx) / rx) ** 2)))
        for k in range(int(rng.integers(1, 3))):
            if 0 <= top - 1 - k < Hc:
                c.data[sx, top - 1 - k, sz] = c.role("rock")
    c.grass_cap("grass", depth=1, drip=2, drip_chance=0.5, under=("rock",), period=None)
    upscale(c, g)
    bevel(g, c, closed=(), vertical=True, top=True)
    strata_from_top(g, 2 * Hc, [(4, "soil"), (12, "stone"), (22, "rock"), (40, "stone"), (10 ** 4, "rock.shade")],
                    seed=ctx.seed, dither=0.8)
    # soffit shade: undersides read darker
    und = g.solid & ~np.pad(g.solid, ((0, 0), (1, 0), (0, 0)))[:, :-1, :]
    g.fill(und & ~g.is_any(*GRASS), "rock.shade")
    rock_flecks(g, seed=ctx.seed)
    top_faces_light(g, seed=ctx.seed, chance=0.3)
    grass_flecks(g, seed=ctx.seed)
    moss_drips(g, ctx.seed, chance=0.01)


def build_islet(g: VoxelGrid, ctx, R: float, Hs: int):
    """Stepping islet: flat grass top of radius R studs over a short stepped cone, walkable. Same builder as the sky rocks
    with a squat profile; top surface at fine row 2*Hs."""
    build_skyrock(g, ctx, R, Hs, hold=2)
