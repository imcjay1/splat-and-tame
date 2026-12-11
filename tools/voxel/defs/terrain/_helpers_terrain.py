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


def coarse_grid(g: VoxelGrid, seed_off: int = 1000) -> VoxelGrid:
    """A coarse (1 stud) grid for the same footprint as fine grid g."""
    assert g.W % Q == 0 and g.H % Q == 0 and g.D % Q == 0, g.shape
    return VoxelGrid(g.W // Q, g.H // Q, g.D // Q, seed=g.seed + seed_off)


def upscale(c: VoxelGrid, g: VoxelGrid):
    """Copy coarse grid c into fine grid g (every coarse voxel becomes 2x2x2 fine voxels), roles by name."""
    up = np.repeat(np.repeat(np.repeat(c.data, Q, 0), Q, 1), Q, 2)
    out = np.zeros_like(up)
    for i, name in enumerate(c.roles[1:], start=1):
        out[up == i] = g.role(name)
    g.data[:] = out


GRASS = ("grass", "grass.light", "grass.shade")


def jitter_depth(g: VoxelGrid, amt: float = 1.0, seed: int = 0):
    """Per-voxel integer offset in -1..1 used to dither band edges so strata read as rock, not stripes."""
    r = noise.hash3(g.X, g.Y, g.Z, g.seed + 777 + seed)
    return np.round((r - 0.5) * 2 * amt).astype(int)


def strata_from_top(g: VoxelGrid, top: int, bands, exclude=GRASS, under=None, dither=0.75, seed=0):
    """Repaint solid (non-grass) cells by depth below fine row `top` (exclusive top face).
    bands = [(depth_end_fine, role), ...] top-down; the last role runs to the bottom. Edges are dithered by +-1 fine voxel."""
    depth = (top - 1 - g.Y) + jitter_depth(g, dither, seed)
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
    strata_from_top(g, 2 * H, bands, seed=seed, dither=0.75)
    rock_flecks(g, seed=seed)
    top_faces_light(g, seed=seed, chance=0.5)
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
        s = solid_outer(W, Hc, D, P, chamfer=2 if var == "A" else 3)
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
    finish_wall(g, c, H, drip=3, chance=0.6, seed=seed, period=g.W, closed=closed)


def bevel(g: VoxelGrid, c: VoxelGrid, closed=(), vertical=True, top=True, bottom=False):
    """Stepped bevel on the fine grid: every convex edge of every coarse block loses its outer half-stud voxel column
    (vertical edges) or row (top edges), the pack's blocky-round look. Sides listed in `closed` count as solid, so
    nothing is chipped across a tile seam. Call after upscale()."""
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

    s = c.solid
    if vertical:
        for sx in (-1, 1):
            for sz in (-1, 1):
                E = s & ~nb(sx, 0, 0) & ~nb(0, 0, sz)
                xs, ys, zs = np.nonzero(E)
                for dy in (0, 1):
                    g.data[2 * xs + (sx > 0), 2 * ys + dy, 2 * zs + (sz > 0)] = 0
    if top:
        for sx in (-1, 1):
            E = s & ~nb(0, 1, 0) & ~nb(sx, 0, 0)
            xs, ys, zs = np.nonzero(E)
            for dz in (0, 1):
                g.data[2 * xs + (sx > 0), 2 * ys + 1, 2 * zs + dz] = 0
        for sz in (-1, 1):
            E = s & ~nb(0, 1, 0) & ~nb(0, 0, sz)
            xs, ys, zs = np.nonzero(E)
            for dx in (0, 1):
                g.data[2 * xs + dx, 2 * ys + 1, 2 * zs + (sz > 0)] = 0
    if bottom:
        for sx in (-1, 1):
            E = s & ~nb(0, -1, 0) & ~nb(sx, 0, 0)
            xs, ys, zs = np.nonzero(E)
            for dz in (0, 1):
                g.data[2 * xs + (sx > 0), 2 * ys, 2 * zs + dz] = 0
        for sz in (-1, 1):
            E = s & ~nb(0, -1, 0) & ~nb(0, 0, sz)
            xs, ys, zs = np.nonzero(E)
            for dx in (0, 1):
                g.data[2 * xs + dx, 2 * ys, 2 * zs + (sz > 0)] = 0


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
