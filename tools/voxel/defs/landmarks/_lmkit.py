"""Landmark toolkit: a big voxel grid in landmark-local studs, split into several meshes, plus a far silhouette.

Why a separate toolkit: a landmark is 180 to 300 studs tall. At one voxel per stud that is a 7 million cell grid, too
big for one MeshPart (Roblox decimates past 20,000 triangles, the kit caps assets at 10,000, and a texture renders at
1,024 px at most). So a landmark is authored once as a whole (so shapes, colours and ambient occlusion run across the
seams), then every voxel is labelled with the piece it belongs to and each piece is meshed on its own. A face between
two pieces is hidden by the other piece's voxel, exactly as inside one mesh, so the seams cost nothing and show
nothing. Fine detail near walkable spots (door frames, lanterns, steps) goes in 0.5-stud detail grids.

Coordinates: studs, relative to the landmark anchor (its base centre at the summit floor, y = 0). +Y up, -Z north
(the kit's "front"). Index (i, j, k) of a grid cell = stud position / voxel + origin.
"""
from __future__ import annotations

import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
if TOOLS not in sys.path:
    sys.path.insert(0, TOOLS)

from voxkit import mesher, noise  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402
from voxkit.mesher import MeshResult, Part  # noqa: E402


class LGrid(VoxelGrid):
    """VoxelGrid placed in landmark space, with a per-voxel piece label.

    lo, hi: stud bounds of the grid (lo inclusive, hi exclusive), on the voxel lattice. The anchor (0, 0, 0) must lie
    on the lattice too, which it does whenever lo is a whole multiple of the voxel size."""

    def __init__(self, lo, hi, voxel: float, seed: int = 0):
        self.voxel = float(voxel)
        self.lo = np.array(lo, float)
        self.hi = np.array(hi, float)
        dims = np.round((self.hi - self.lo) / self.voxel).astype(int)
        super().__init__(int(dims[0]), int(dims[1]), int(dims[2]), seed=seed)
        self.origin = -self.lo / self.voxel  # index-space position of the anchor
        self.label = np.zeros(self.shape, np.uint8)
        self.pieces: list[str] = ["<none>"]
        self._piece_ix: dict[str, int] = {}
        self.cur_piece = 0
        # stud coordinates of every cell centre, as broadcastable 1D axes (cheap: no full 3D arrays)
        self.xs = (np.arange(self.W) + 0.5) * self.voxel + self.lo[0]
        self.ys = (np.arange(self.H) + 0.5) * self.voxel + self.lo[1]
        self.zs = (np.arange(self.D) + 0.5) * self.voxel + self.lo[2]

    # ---- pieces -----------------------------------------------------------------------------------------------
    def piece(self, name: str | None):
        """Every fill until the next call is labelled with this piece (None: keep the label already there)."""
        if name is None:
            self.cur_piece = -1
            return
        if name not in self._piece_ix:
            self._piece_ix[name] = len(self.pieces)
            self.pieces.append(name)
        self.cur_piece = self._piece_ix[name]

    def piece_mask(self, name: str) -> np.ndarray:
        ix = self._piece_ix.get(name)
        return np.zeros(self.shape, bool) if ix is None else (self.label == ix) & self.solid

    def fill(self, mask, role):
        super().fill(mask, role)
        if role is not None and self.cur_piece >= 0:
            self.label[mask] = self.cur_piece

    def relabel(self, mask, name: str):
        self.piece(name)
        self.label[mask & self.solid] = self.cur_piece

    # ---- stud <-> index ---------------------------------------------------------------------------------------
    def ix(self, x, y, z):
        return (int(math.floor((x - self.lo[0]) / self.voxel)), int(math.floor((y - self.lo[1]) / self.voxel)),
                int(math.floor((z - self.lo[2]) / self.voxel)))

    def window(self, lo, hi):
        """Index slices covering the stud box [lo, hi), clipped to the grid, plus the stud coordinates in it."""
        i0 = [max(0, int(math.floor((lo[a] - self.lo[a]) / self.voxel))) for a in range(3)]
        i1 = [min(self.shape[a], int(math.ceil((hi[a] - self.lo[a]) / self.voxel))) for a in range(3)]
        sl = tuple(slice(i0[a], max(i0[a], i1[a])) for a in range(3))
        x = self.xs[sl[0]][:, None, None]
        y = self.ys[sl[1]][None, :, None]
        z = self.zs[sl[2]][None, None, :]
        return sl, x, y, z

    def put(self, sl, sub, role):
        """Fill a window-local mask; returns the full-size mask."""
        m = np.zeros(self.shape, bool)
        m[sl] = sub
        self.fill(m, role)
        return m


def snap(v, q):
    """Snap cell-centre stud coordinates to the centre of a q-stud block, so a shape steps in q-stud blocks: the
    chunky look at landmark scale (24 to 35 steps across a lobe) for the triangle cost of a q-stud grid."""
    if q <= 0:
        return v
    return np.floor(v / q) * q + q / 2.0


# ---- shapes (all in studs) ------------------------------------------------------------------------------------
def blob(g: LGrid, c, r, role, p=2.2, q=2.0, qy=None, flat_below=None, wobble=0.0, wscale=10.0, seed=0, mask_only=False):
    """Superellipsoid lobe. p = 2 is round, 2.4 to 3 is the pack's rounded-box look. flat_below cuts the lobe flat at
    that height (cloud pads and puff canopies have flat undersides). wobble roughens the radius with 3D noise."""
    cx, cy, cz = c
    rx, ry, rz = r
    pad = max(rx, ry, rz) * (1 + wobble) + 2 * q
    sl, x, y, z = g.window((cx - pad, cy - pad, cz - pad), (cx + pad, cy + pad, cz + pad))
    qy = q if qy is None else qy
    X, Y, Z = snap(x, q), snap(y, qy), snap(z, q)
    d = np.abs((X - cx) / rx) ** p + np.abs((Y - cy) / ry) ** p + np.abs((Z - cz) / rz) ** p
    lim = 1.0
    if wobble:
        n = _noise3(X, Y, Z, wscale, g.seed + seed)
        lim = 1.0 + (n - 0.5) * 2 * wobble
    sub = d <= lim
    if flat_below is not None:
        sub = sub & (Y >= flat_below)
    if mask_only:
        m = np.zeros(g.shape, bool)
        m[sl] = sub
        return m
    return g.put(sl, sub, role)


def _noise3(X, Y, Z, scale, seed):
    """Smooth 3D value noise at arbitrary stud positions (broadcast arrays)."""
    fx, fy, fz = X / scale, Y / scale, Z / scale
    x0, y0, z0 = np.floor(fx), np.floor(fy), np.floor(fz)
    tx, ty, tz = [(t * t * (3 - 2 * t)) for t in (fx - x0, fy - y0, fz - z0)]
    x0, y0, z0 = (a.astype(np.int64) for a in (x0, y0, z0))
    acc = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (tx if dx else 1 - tx) * (ty if dy else 1 - ty) * (tz if dz else 1 - tz)
                acc = acc + w * noise.hash3(x0 + dx, y0 + dy, z0 + dz, seed)
    return acc


def tube(g: LGrid, pts, radii, role, q=2.0, squash=1.0, mask_only=False, p=2.0):
    """Chain of capsules through pts [(x, y, z), ...] with radius radii[i] at each point (linear between): trunks,
    roots, branches, candy ropes. squash < 1 flattens the cross-section vertically (roots lie low). p > 2 squares the
    cross-section off a little (chunky)."""
    pts = [np.array(pt, float) for pt in pts]
    full = np.zeros(g.shape, bool)
    for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
        lo = np.minimum(a, b) - max(ra, rb) - 2 * q
        hi = np.maximum(a, b) + max(ra, rb) + 2 * q
        sl, x, y, z = g.window(lo, hi)
        X, Y, Z = snap(x, q), snap(y, q), snap(z, q)
        ab = b - a
        L2 = float(ab @ ab) or 1e-9
        t = np.clip(((X - a[0]) * ab[0] + (Y - a[1]) * ab[1] + (Z - a[2]) * ab[2]) / L2, 0, 1)
        dx = X - (a[0] + t * ab[0])
        dy = (Y - (a[1] + t * ab[1])) / squash
        dz = Z - (a[2] + t * ab[2])
        r = ra + (rb - ra) * t
        if p == 2.0:
            sub = dx * dx + dy * dy + dz * dz <= r * r
        else:
            sub = (np.abs(dx) ** p + np.abs(dy) ** p + np.abs(dz) ** p) <= r ** p
        full[sl] |= sub
    if not mask_only:
        g.fill(full, role)
    return full


def prism(g: LGrid, cx, cz, y0, y1, r0, r1, role, sides=8, rot=0.0, q=1.0, mask_only=False, rz_ratio=1.0, twist=0.0):
    """Regular polygon column, radius r0 at y0 to r1 at y1, optionally twisting (degrees over its height): crystal
    shafts (6 sides), octagonal tiers, soft-serve swirls."""
    pad = max(r0, r1) + 2 * q
    sl, x, y, z = g.window((cx - pad, y0, cz - pad), (cx + pad, y1, cz + pad))
    X, Y, Z = snap(x, q), snap(y, q), snap(z, q)
    t = np.clip((Y - y0) / max(1e-6, (y1 - y0)), 0, 1)
    r = r0 + (r1 - r0) * t
    dx, dz = X - cx, (Z - cz) / rz_ratio
    ang = np.arctan2(dz, dx) - math.radians(rot) - np.radians(twist) * t
    seg = 2 * math.pi / sides
    a = (ang % seg) - seg / 2
    rho = np.sqrt(dx * dx + dz * dz)
    sub = (rho * np.cos(a) <= r * math.cos(seg / 2)) & (Y >= y0) & (Y < y1)
    if mask_only:
        m = np.zeros(g.shape, bool)
        m[sl] = sub
        return m
    return g.put(sl, sub, role)


def box(g: LGrid, lo, hi, role, mask_only=False):
    sl, x, y, z = g.window(lo, hi)
    sub = (x >= lo[0]) & (x < hi[0]) & (y >= lo[1]) & (y < hi[1]) & (z >= lo[2]) & (z < hi[2])
    if mask_only:
        m = np.zeros(g.shape, bool)
        m[sl] = sub
        return m
    return g.put(sl, sub, role)


# ---- surface helpers ------------------------------------------------------------------------------------------
def shift(m, dx=0, dy=0, dz=0):
    """m shifted by whole cells (out-of-range cells become False)."""
    out = np.zeros_like(m)
    src = [slice(None)] * 3
    dst = [slice(None)] * 3
    for a, d in enumerate((dx, dy, dz)):
        if d > 0:
            src[a], dst[a] = slice(0, -d), slice(d, None)
        elif d < 0:
            src[a], dst[a] = slice(-d, None), slice(0, d)
    out[tuple(dst)] = m[tuple(src)]
    return out


def top_cells(g, mask=None):
    s = g.solid
    t = s & ~shift(s, dy=-1)
    return t if mask is None else t & mask


def under_cells(g, mask=None, depth=1):
    s = g.solid
    u = s & ~shift(s, dy=1)
    cur = u
    for _ in range(depth - 1):
        cur = shift(cur, dy=1) & s
        u |= cur
    return u if mask is None else u & mask


def surface(g, mask=None):
    s = g.solid
    e = ~shift(s, dx=1) | ~shift(s, dx=-1) | ~shift(s, dy=1) | ~shift(s, dy=-1) | ~shift(s, dz=1) | ~shift(s, dz=-1)
    e &= s
    return e if mask is None else e & mask


def hashmask(g, mask, chance, seed, cell=1):
    """Random cells (or cell x cell clumps) inside mask."""
    r = noise.hash3(g.X // cell, g.Y // cell, g.Z // cell, g.seed + seed)
    return mask & (r < chance)


def noise2(g, scale, seed, octaves=2):
    """2D (x, z) value noise over the grid, broadcast along y."""
    return noise.value2d(g.W, g.D, scale / g.voxel, g.seed + seed, octaves=octaves)[:, None, :]


# ---- meshing --------------------------------------------------------------------------------------------------
def mesh_piece(g: LGrid, piece_mask: np.ndarray, materials: dict, name: str, k: int = 4, pad: int = 1,
               occ_extra: np.ndarray | None = None) -> MeshResult:
    """Mesh only the voxels in piece_mask, hiding faces against ANY solid voxel of the whole grid (and occ_extra).
    Same parts, atlas and UV rules as voxkit.mesher.mesh; vertex positions are relative to the landmark anchor."""
    data = g.data
    role_mat = {i: materials.get(r.split(".")[0], {"material": "SmoothPlastic"}) for i, r in enumerate(g.roles[1:], 1)}
    transparent = np.zeros(256, bool)
    for i, m in role_mat.items():
        transparent[i] = m.get("transparency", 0) > 0
    solid = data > 0
    opaque = solid & ~transparent[data]
    if occ_extra is not None:
        opaque = opaque | occ_extra
    parts: list[Part] = []
    base_ids = [i for i, m in role_mat.items() if m.get("material", "SmoothPlastic") == "SmoothPlastic"]
    if base_ids:
        mask = np.isin(data, base_ids) & piece_mask
        q = mesher.greedy(mask, opaque, 0)
        if len(q):
            parts.append(Part(name, "SmoothPlastic", True, None, q))
    for i, m in role_mat.items():
        if i in base_ids:
            continue
        mask = (data == i) & piece_mask
        if not mask.any():
            continue
        q = mesher.greedy(mask, opaque | mask, 0)
        if len(q):
            role = g.roles[i]
            pname = f"{name}_{role.replace('.', '_').title().replace('_', '')}"
            parts.append(Part(pname, m.get("material", "SmoothPlastic"), False, role, q,
                              transparency=float(m.get("transparency", 0))))
    tex = next((p for p in parts if p.textured), None)
    atlas = (0, 0)
    if tex is not None:
        while True:
            sizes = [(int(qq[4]) * k + 2 * pad, int(qq[5]) * k + 2 * pad) for qq in tex.quads]
            area = sum(w * h for w, h in sizes)
            width = max(64, mesher._pow2(int(np.ceil(np.sqrt(area * 1.15)))))
            width = max(width, mesher._pow2(max(w for w, _ in sizes)))
            placed = None
            while width <= mesher.MAX_ATLAS:
                pos, used = mesher._pack(sizes, width)
                if pos is not None and used <= width:
                    placed = (pos, used)
                    break
                width *= 2
            if placed is not None:
                pos, used = placed
                height = max(64, mesher._pow2(used))
                break
            if k == 1:
                raise RuntimeError(f"{name}: surface too large for a 1024 atlas; split the piece")
            k -= 1
        tex.rects = np.array([(x + pad, y + pad) for x, y in pos], dtype=np.int32)
        atlas = (width, height)
    for p in parts:
        mesher._geometry(p, g.origin, g.voxel, k, atlas)
    allpos = np.concatenate([p.positions for p in parts]) if parts else np.zeros((1, 3))
    return MeshResult(parts, k, atlas, g.voxel, g.shape, allpos.min(0), allpos.max(0))


def upsample_occ(coarse: LGrid, fine: LGrid) -> np.ndarray:
    """Occupancy of a coarse grid sampled at a finer grid's cell centres (to hide detail faces buried in the mass)."""
    xi = np.floor((fine.xs - coarse.lo[0]) / coarse.voxel).astype(int)
    yi = np.floor((fine.ys - coarse.lo[1]) / coarse.voxel).astype(int)
    zi = np.floor((fine.zs - coarse.lo[2]) / coarse.voxel).astype(int)
    ok = [(a >= 0) & (a < n) for a, n in zip((xi, yi, zi), coarse.shape)]
    s = coarse.solid
    out = s[np.clip(xi, 0, coarse.W - 1)][:, np.clip(yi, 0, coarse.H - 1)][:, :, np.clip(zi, 0, coarse.D - 1)]
    return out & ok[0][:, None, None] & ok[1][None, :, None] & ok[2][None, None, :]


def far_grid(g: LGrid, f: int, threshold: float = 0.3, keep_roles_from=None, seed: int = 0,
             skip_roles: tuple[str, ...] = ("glow",), min_y: float | None = None) -> LGrid:
    """Downsample the mass grid by f (an f-stud voxel, still on the 1-stud lattice) for the far silhouette.
    A block is solid if at least `threshold` of it is filled; it takes the most common role among the block's
    surface voxels (what you would actually see), so the far version keeps the near version's colour layout."""
    W, H, D = g.shape
    pw, ph, pd = (-W) % f, (-H) % f, (-D) % f
    lo = g.lo.copy()
    lo -= np.array([0, 0, 0])
    data = np.pad(g.data, ((0, pw), (0, ph), (0, pd)))
    skip = [g._role_ix[r] for r in skip_roles if r in g._role_ix]
    if skip:
        data = np.where(np.isin(data, skip), 0, data)
    surf = np.pad(surface(g), ((0, pw), (0, ph), (0, pd)))
    Wc, Hc, Dc = data.shape[0] // f, data.shape[1] // f, data.shape[2] // f
    blocks = data.reshape(Wc, f, Hc, f, Dc, f).transpose(0, 2, 4, 1, 3, 5).reshape(Wc, Hc, Dc, f ** 3)
    sb = surf.reshape(Wc, f, Hc, f, Dc, f).transpose(0, 2, 4, 1, 3, 5).reshape(Wc, Hc, Dc, f ** 3)
    frac = (blocks > 0).mean(-1)
    solid = frac >= threshold
    fg = LGrid(g.lo, g.lo + np.array([Wc, Hc, Dc]) * f * g.voxel, f * g.voxel, seed=g.seed + seed)
    # majority role, preferring surface voxels
    nroles = len(g.roles)
    weights = (blocks > 0) * (1 + 8 * sb)
    best = np.zeros((Wc, Hc, Dc), np.int32)
    bestw = np.zeros((Wc, Hc, Dc))
    for r in range(1, nroles):
        if r in skip:
            continue
        w = ((blocks == r) * weights).sum(-1)
        upd = w > bestw
        best[upd] = r
        bestw[upd] = w[upd]
    if min_y is not None:  # under the summit floor the terrain hides it anyway
        yc = g.lo[1] + (np.arange(Hc) + 0.5) * f * g.voxel
        solid &= (yc >= min_y)[None, :, None]
    # drop blocks with at most one face neighbour: specks that cost triangles and read as noise at distance
    nb = sum(np.roll(solid, s_, a) for a in range(3) for s_ in (1, -1))
    solid &= nb >= 2
    for r in range(1, nroles):
        if r in skip:
            continue
        m = solid & (best == r)
        if m.any():
            fg.fill(m, g.roles[r])
    return fg


def helix(y0, y1, turns, outer, tube_r, phase=0.0, per_turn=24):
    """Points and radii of a soft-serve coil: a tube winding up from y0 to y1 with `turns` turns. outer(t) is the
    outer radius of the coil and tube_r(t) its tube radius, for t in 0..1 along the coil."""
    pts, rad = [], []
    n = max(2, int(turns * per_turn))
    for i in range(n + 1):
        t = i / n
        a = phase + 2 * math.pi * turns * t
        r = tube_r(t)
        R = max(0.0, outer(t) - r)
        pts.append((math.cos(a) * R, y0 + (y1 - y0) * t, math.sin(a) * R))
        rad.append(r)
    return pts, rad


def fill_cavities(g: LGrid) -> int:
    """Fill fully enclosed empty cells (they would only add hidden inner faces), taking a neighbour's role.
    Needs scipy; without it the cavities stay (harmless, a few wasted triangles)."""
    try:
        from scipy import ndimage
    except ImportError:  # pragma: no cover
        return 0
    filled = ndimage.binary_fill_holes(g.solid)
    cav = filled & ~g.solid
    if cav.any():
        src = np.where(cav, 0, g.data)
        for _ in range(64):
            upd = cav & (src == 0)
            if not upd.any():
                break
            fillv = np.maximum.reduce([shift(src, dy=-1), shift(src, dy=1), shift(src, dx=1), shift(src, dx=-1),
                                       shift(src, dz=1), shift(src, dz=-1)])
            upd &= fillv > 0
            src[upd] = fillv[upd]
        g.data[cav] = src[cav]
        lab = np.where(cav, 0, g.label)
        for _ in range(64):
            upd = cav & (lab == 0)
            if not upd.any():
                break
            lv = np.maximum.reduce([shift(lab, dy=-1), shift(lab, dy=1), shift(lab, dx=1), shift(lab, dx=-1),
                                    shift(lab, dz=1), shift(lab, dz=-1)])
            upd &= lv > 0
            lab[upd] = lv[upd]
        g.label[cav] = lab[cav]
    return int(cav.sum())


def crystal(g: LGrid, base, axis, length, r0, r1, tip, role, sides=6, rot=0.0, q=1.0, mask_only=False):
    """Oriented crystal shaft: a `sides`-gon prism from `base` along `axis` (any direction), radius r0 at the base to
    r1 at length - tip, then a pyramid tip of length `tip`. Returns the mask, plus a per-cell facet index (0 .. sides-1)
    and the 0..1 position along the axis, for faceted painting."""
    a = np.asarray(axis, float)
    a /= np.linalg.norm(a)
    b = np.asarray(base, float)
    end = b + a * length
    pad = max(r0, r1) + 2 * q
    sl, x, y, z = g.window(np.minimum(b, end) - pad, np.maximum(b, end) + pad)
    X, Y, Z = snap(x, q), snap(y, q), snap(z, q)
    dx, dy, dz = X - b[0], Y - b[1], Z - b[2]
    t = dx * a[0] + dy * a[1] + dz * a[2]
    # perpendicular frame: u horizontal-ish, v = a x u
    ref = np.array([0.0, 1.0, 0.0]) if abs(a[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
    u = np.cross(ref, a)
    u /= np.linalg.norm(u)
    v = np.cross(a, u)
    pu = dx * u[0] + dy * u[1] + dz * u[2]
    pv = dx * v[0] + dy * v[1] + dz * v[2]
    body = length - tip
    r = np.where(t <= body, r0 + (r1 - r0) * np.clip(t / max(body, 1e-6), 0, 1),
                 r1 * np.clip((length - t) / max(tip, 1e-6), 0, 1))
    ang = np.arctan2(pv, pu) - math.radians(rot)
    seg = 2 * math.pi / sides
    aa = (ang % seg) - seg / 2
    rho = np.sqrt(pu * pu + pv * pv)
    sub = (rho * np.cos(aa) <= r * math.cos(seg / 2)) & (t >= 0) & (t <= length)
    facet = np.zeros(g.shape, np.int8)
    facet[sl] = np.broadcast_to((np.floor((ang % (2 * math.pi)) / seg)).astype(np.int8), sub.shape)
    along = np.zeros(g.shape, np.float32)
    along[sl] = np.broadcast_to(np.clip(t / length, 0, 1), sub.shape)
    m = np.zeros(g.shape, bool)
    m[sl] = sub
    if not mask_only:
        g.fill(m, role)
    return m, facet, along


# ---- collision primitives (assembly JSON) ---------------------------------------------------------------------
# Every entry: name, shape (Roblox Part.Shape or "Wedge" for a WedgePart), size (Part.Size), position (relative to the
# landmark anchor), orientation (Part.Orientation in degrees, i.e. CFrame.fromOrientation(rad(x), rad(y), rad(z)),
# YXZ order), walkable, note. Build: part.CFrame = anchor * CFrame.new(position) * CFrame.fromOrientation(...).
def _r(v):
    return [round(float(x), 2) for x in v]


def coll_box(name, lo, hi, yaw=0.0, walkable=False, note=None):
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    e = {"name": name, "shape": "Block", "size": _r(hi - lo), "position": _r((lo + hi) / 2),
         "orientation": [0, round(yaw, 2), 0], "walkable": walkable}
    if note:
        e["note"] = note
    return e


def coll_cylinder(name, base, height, radius, walkable=False, note=None):
    """Vertical cylinder standing on `base`. Roblox's Cylinder axis is the part's X, hence orientation (0, 0, 90)."""
    b = np.asarray(base, float)
    e = {"name": name, "shape": "Cylinder", "size": _r((height, 2 * radius, 2 * radius)),
         "position": _r(b + (0, height / 2, 0)), "orientation": [0, 0, 90], "walkable": walkable}
    if note:
        e["note"] = note
    return e


def coll_wedge(name, high_top, low_top, width, note=None):
    """WedgePart ramp from low_top (outer end, at its top surface) up to high_top. A Roblox wedge's slope faces its
    Front (-Z), so the part's LookVector points down-slope, toward the low end; its bottom face sits at low_top.y."""
    h, l = np.asarray(high_top, float), np.asarray(low_top, float)
    d = np.array([l[0] - h[0], 0.0, l[2] - h[2]])
    L = float(np.linalg.norm(d)) or 1.0
    look = d / L
    height = max(1.0, h[1] - l[1])
    ry = math.degrees(math.atan2(-look[0], -look[2]))
    mid = (h + l) / 2
    e = {"name": name, "shape": "Wedge", "size": _r((width, height, L)),
         "position": _r((mid[0], l[1] + height / 2, mid[2])), "orientation": [0, round(ry, 2), 0],
         "lookVector": _r(look), "walkable": True}
    if note:
        e["note"] = note
    return e


def coll_from_v1(entries):
    """v1 entries used centre / rotation; convert to position / orientation."""
    out = []
    for c in entries:
        c = dict(c)
        c["position"] = c.pop("centre")
        c["orientation"] = c.pop("rotation", [0, 0, 0])
        c.setdefault("walkable", False)
        out.append(c)
    return out
