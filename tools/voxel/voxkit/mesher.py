"""Greedy mesher, two texture modes.

shared (default, world_spec 2.3): every kit piece UVs into the area's shared 512 px atlas. Faces merge only with
    faces of the same colour role, quads are capped at 16 x 16 voxels on a 16-voxel lattice, and each voxel face maps
    to its own 4 px atlas cell, so per-voxel jitter survives greedy meshing. Swapping an area palette = swapping
    TextureID; one texture per area instead of one per piece (phone memory) and no per-piece image uploads.
unique: faces merge by geometry only and each quad gets its own block in a per-piece atlas with per-voxel jitter,
    directional shade and corner AO baked in (bake()). Fewer triangles and richer shading, but one texture per piece
    per palette: use for landmarks and hero pieces only.

Neon roles become separate untextured parts (Color from the palette). Transparent roles (Water) become their own
textured part so Transparency can be set on it alone.
"""
from __future__ import annotations

import ctypes
import os
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field

import numpy as np

from .grid import VoxelGrid
from .palette import Palette
from . import noise, roles as R

HERE = os.path.dirname(os.path.abspath(__file__))
DIR_SHADE = {0: 0.89, 1: 0.89, 2: 1.0, 3: 0.76, 4: 0.94, 5: 0.94}  # unique mode only
AO_LEVELS = np.array([1.0, 0.88, 0.79, 0.70])
MAX_ATLAS = 1024
CAP = R.CELLS  # 16
UV_INSET = 0.5  # px: keeps bilinear sampling inside the quad's own cells (no bleed from the next swatch)

_lib = None


def _load_lib():
    """Compile greedy.c once per machine into a cache dir; fall back to Python if there is no compiler."""
    global _lib
    if _lib is not None:
        return _lib or None
    src = os.path.join(HERE, "csrc", "greedy.c")
    cache = os.environ.get("VOXKIT_CACHE", os.path.join(tempfile.gettempdir(), "voxkit"))
    os.makedirs(cache, exist_ok=True)
    so = os.path.join(cache, f"greedy2_{int(os.path.getmtime(src))}_{os.path.getsize(src)}.so")
    try:
        if not os.path.exists(so):
            tmp = so + f".{os.getpid()}.tmp"
            subprocess.check_call(["gcc", "-O2", "-shared", "-fPIC", "-o", tmp, src],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            os.replace(tmp, so)  # atomic, safe with parallel builders
        lib = ctypes.CDLL(so)
        lib.greedy2.restype = ctypes.c_int
        lib.greedy2.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int,
                                ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
        _lib = lib
    except Exception as e:  # pragma: no cover
        print(f"[voxkit] C mesher unavailable ({e}); using the slower Python mesher", file=sys.stderr)
        _lib = False
    return _lib or None


def _greedy_py(key, occ, closed=0, cap=0, with_key=False):
    W, H, D = key.shape
    dims = (W, H, D)
    quads = []
    for d in range(6):
        a, sg = d // 2, (1 if d % 2 == 0 else -1)
        ua, va = (a + 1) % 3, (a + 2) % 3
        m = np.transpose(key, (a, ua, va))
        o = np.transpose(occ, (a, ua, va)).astype(bool)
        nb = np.zeros_like(o)
        if sg > 0:
            nb[:-1] = o[1:]
            nb[-1] = bool((closed >> d) & 1)
        else:
            nb[1:] = o[:-1]
            nb[0] = bool((closed >> d) & 1)
        vis = np.where(nb, 0, m)
        for s in range(dims[a]):
            m2 = vis[s].astype(np.int32).copy()
            if not m2.any():
                continue
            U, V = m2.shape
            for u in range(U):
                v = 0
                while v < V:
                    k = m2[u, v]
                    if not k:
                        v += 1
                        continue
                    vlim = min(V, (v // cap + 1) * cap) if cap else V
                    ulim = min(U, (u // cap + 1) * cap) if cap else U
                    dv = 1
                    while v + dv < vlim and m2[u, v + dv] == k:
                        dv += 1
                    du = 1
                    while u + du < ulim and (m2[u + du, v:v + dv] == k).all():
                        du += 1
                    m2[u:u + du, v:v + dv] = 0
                    quads.append((d, s, u, v, du, dv, k))
                    v += dv
    q = np.array(quads, dtype=np.int32).reshape(-1, 7)
    return q if with_key else q[:, :6]


def greedy(key: np.ndarray, occ: np.ndarray, closed: int = 0, cap: int = 0, with_key: bool = False) -> np.ndarray:
    """key: grid, 0 = not meshed, else a merge key (a bool mask works: one key). Returns (n, 6) int32
    dir, slice, u0, v0, du, dv (the original API), or (n, 7) with the key last when with_key=True."""
    lib = _load_lib()
    k = np.ascontiguousarray(key, dtype=np.uint8)
    if lib is None:
        return _greedy_py(k, occ, closed, cap, with_key)
    o = np.ascontiguousarray(occ, dtype=np.uint8)
    W, H, D = k.shape
    cap_n = max(1024, int((k > 0).sum()) * 6 + 16)
    out = np.zeros(cap_n * 7, dtype=np.int32)
    n = lib.greedy2(k.ctypes.data, o.ctypes.data, W, H, D, int(closed), int(cap), out.ctypes.data, cap_n)
    if n < 0:
        raise RuntimeError("greedy mesher overflow")
    q = out[:n * 7].reshape(n, 7).copy()
    return q if with_key else q[:, :6].copy()


CLOSED_BITS = {"+x": 1, "-x": 2, "+y": 4, "-y": 8, "+z": 16, "-z": 32}


@dataclass
class Part:
    """One MeshPart's worth of geometry."""
    name: str
    material: str
    textured: bool
    role: str | None  # Neon parts take their Color from this role
    quads: np.ndarray
    transparency: float = 0.0
    rects: np.ndarray | None = None  # unique mode: per quad atlas origin
    positions: np.ndarray | None = None
    normals: np.ndarray | None = None
    uvs: np.ndarray | None = None
    indices: np.ndarray | None = None
    slots: np.ndarray | None = None  # shared mode: merge key (grid role index) -> atlas slot

    @property
    def tris(self) -> int:
        return int(len(self.quads) * 2)


@dataclass
class MeshResult:
    parts: list[Part]
    k: int
    atlas_size: tuple[int, int]
    voxel: float
    grid_shape: tuple[int, int, int]
    bounds_min: np.ndarray = field(default_factory=lambda: np.zeros(3))
    bounds_max: np.ndarray = field(default_factory=lambda: np.zeros(3))
    mode: str = "unique"  # last, so the original positional constructor still works
    pad: int = 1  # gutter round every face in the baked atlas, in texels
    wrap: bool = False  # tileable ground: the gutter of a horizontal face wraps (the tile's own far edge) and unused atlas takes the mean colour

    @property
    def tris(self) -> int:
        return sum(p.tris for p in self.parts)

    @property
    def textured(self) -> Part | None:
        return next((p for p in self.parts if p.textured), None)


def _pack(sizes, width):
    order = sorted(range(len(sizes)), key=lambda i: (-sizes[i][1], -sizes[i][0]))
    pos = [None] * len(sizes)
    x = y = shelf = 0
    for i in order:
        w, h = sizes[i]
        if w > width:
            return None, 0
        if x + w > width:
            y += shelf
            x = shelf = 0
        pos[i] = (x, y)
        x += w
        shelf = max(shelf, h)
    return pos, y + shelf


def _pow2(n: int) -> int:
    p = 1
    while p < n:
        p *= 2
    return p


def _part_name(name: str, role: str) -> str:
    return f"{name}_{role.replace('.', '_').title().replace('_', '')}"  # same names as the first pipeline


def _material(pm, role: str) -> dict:
    if hasattr(pm, "material"):
        return pm.material(role)
    base = role.split(".")[0]  # old API: a materials dict keyed by base role name
    return pm.get(base) or pm.get(R.canonical(base) if R.is_known(base) else base) or {"material": "SmoothPlastic"}


def mesh(grid: VoxelGrid, palette, voxel: float, closed: tuple[str, ...] = (), mode: str = "unique",
         k: int = 4, pad: int = 1, name: str = "Asset", wrap: bool = False) -> MeshResult:
    """palette: a Palette (or, as in the original API, its .materials dict). mode: 'unique' (default, per-piece
    baked atlas) or 'shared' (world_spec 2.3 area atlas)."""
    data = grid.data
    closed_bits = sum(CLOSED_BITS[c] for c in closed)
    info = {}
    for i, r in enumerate(grid.roles[1:], start=1):
        m = _material(palette, r)
        slot = R.slot(r, register=True) if mode == "shared" else (R.slot(r) if R.is_known(r) else None)
        info[i] = (r, m.get("material", "SmoothPlastic"), float(m.get("transparency", 0)), slot)
    transparent = np.zeros(256, bool)
    for i, (_, mat, t, _) in info.items():
        transparent[i] = t > 0
    solid = data > 0
    opaque = solid & ~transparent[data]

    groups: dict[tuple, list[int]] = {}
    for i, (r, mat, t, _) in info.items():
        if mat == "Neon":
            groups.setdefault(("neon", r), []).append(i)
        elif mat == "SmoothPlastic" and t == 0:
            groups.setdefault(("base",), []).append(i)
        elif mode == "shared":
            groups.setdefault(("special", mat, t), []).append(i)  # textured from the area atlas, own material
        else:
            groups.setdefault(("flat", r), []).append(i)  # unique mode: one flat-colour part per role, as before

    # merge keys: shared mode keeps roles apart (key = grid role index; slots maps it to the atlas slot), unique mode
    # merges every role of a group into one key as before
    keymap = np.zeros(256, np.uint8)
    slots = np.zeros(256, np.int32)
    for i, (_, _, _, s_) in info.items():
        keymap[i] = i if mode == "shared" else 1
        slots[i] = s_ if s_ is not None else 0
    parts: list[Part] = []
    order = {"base": 0, "special": 1, "flat": 2, "neon": 3}
    for gk in sorted(groups, key=lambda g: (order[g[0]], str(g[1:]))):
        ids = groups[gk]
        member = np.isin(data, ids)
        key = member.astype(np.uint8) if gk[0] in ("neon", "flat") else np.where(member, keymap[data], 0).astype(np.uint8)
        occ = opaque if gk[0] == "base" else (opaque | member)
        cap = CAP if (mode == "shared" and gk[0] in ("base", "special")) else 0
        q = greedy(key, occ, closed_bits, cap, with_key=True)
        if not len(q):
            continue
        if gk[0] == "base":
            parts.append(Part(name, "SmoothPlastic", True, None, q))
            parts[-1].slots = slots
        elif gk[0] == "special":
            r0 = info[ids[0]][0]
            parts.append(Part(_part_name(name, r0.split(".")[0]), gk[1], True, r0, q, transparency=gk[2]))
            parts[-1].slots = slots
        else:
            r = gk[1]
            mat, t = info[ids[0]][1], info[ids[0]][2]
            parts.append(Part(_part_name(name, r), mat, False, r, q, transparency=t))

    atlas = (R.ATLAS, R.ATLAS) if mode == "shared" else (0, 0)
    if mode == "unique":
        tex = next((p for p in parts if p.textured), None)
        if tex is not None:
            while True:
                sizes = [(int(qq[4]) * k + 2 * pad, int(qq[5]) * k + 2 * pad) for qq in tex.quads]
                area = sum(w * h for w, h in sizes)
                width = max(64, _pow2(int(np.ceil(np.sqrt(area * 1.15)))), _pow2(max(w for w, _ in sizes)))
                placed = None
                while width <= MAX_ATLAS:
                    pos, used = _pack(sizes, width)
                    if pos is not None and used <= width:
                        placed = (pos, used)
                        break
                    width *= 2
                if placed is not None:
                    pos, used = placed
                    atlas = (width, max(64, _pow2(used)))
                    break
                if k == 1:
                    raise RuntimeError(f"{name}: surface too large for a 1024 atlas; split it")
                k -= 1
            tex.rects = np.array([(x + pad, y + pad) for x, y in pos], dtype=np.int32)

    W, H, D = grid.shape
    origin = np.array([W / 2.0, 0.0, D / 2.0])
    for p in parts:
        _geometry(p, origin, voxel, k, atlas, mode)
    allpos = np.concatenate([p.positions for p in parts]) if parts else np.zeros((1, 3))
    return MeshResult(parts, k, atlas, voxel, grid.shape, allpos.min(0), allpos.max(0), mode=mode, pad=pad, wrap=wrap)


def _geometry(p: Part, origin, voxel, k, atlas, mode="unique"):
    q = p.quads
    if q.shape[1] == 6:  # quads from the original 6-column API: one merge key
        q = np.concatenate([q, np.ones((len(q), 1), q.dtype)], axis=1)
    n = len(q)
    pos = np.zeros((n, 4, 3))
    nrm = np.zeros((n, 4, 3))
    uv = np.zeros((n, 4, 2))
    for d in range(6):
        sel = np.nonzero(q[:, 0] == d)[0]
        if len(sel) == 0:
            continue
        a, sg = d // 2, (1 if d % 2 == 0 else -1)
        ua, va = (a + 1) % 3, (a + 2) % 3
        s, u0, v0, du, dv, key = (q[sel, i].astype(np.float64) for i in range(1, 7))
        c = s + (1 if sg > 0 else 0)
        cu = [u0, u0 + du, u0 + du, u0]
        cv = [v0, v0, v0 + dv, v0 + dv]
        order = [0, 1, 2, 3] if sg > 0 else [0, 3, 2, 1]
        if p.textured and mode == "shared":
            lut = getattr(p, "slots", None)
            slot = lut[key.astype(int)] if lut is not None else key.astype(int) - 1  # old quads: key = slot + 1
            sx = (slot % R.PER_ROW) * R.SWATCH
            sy = (slot // R.PER_ROW) * R.SWATCH
            bx = sx + (u0 % R.CELLS) * R.CELL_PX
            by = sy + (v0 % R.CELLS) * R.CELL_PX
        for j, ci in enumerate(order):
            pos[sel, j, a] = c
            pos[sel, j, ua] = cu[ci]
            pos[sel, j, va] = cv[ci]
            if not p.textured:
                continue
            if mode == "shared":
                lo_u, lo_v = ci in (0, 3), ci in (0, 1)
                tx = bx + (cu[ci] - u0) * R.CELL_PX + np.where(lo_u, UV_INSET, -UV_INSET)
                ty = by + (cv[ci] - v0) * R.CELL_PX + np.where(lo_v, UV_INSET, -UV_INSET)
                uv[sel, j, 0] = tx / atlas[0]
                uv[sel, j, 1] = ty / atlas[1]
            else:
                rx = p.rects[sel, 0] + (cu[ci] - u0) * k
                ry = p.rects[sel, 1] + (cv[ci] - v0) * k
                uv[sel, j, 0] = rx / atlas[0]
                uv[sel, j, 1] = ry / atlas[1]
        nrm[sel, :, a] = sg
    pos = (pos - origin) * voxel
    p.positions = pos.reshape(-1, 3).astype(np.float32)
    p.normals = nrm.reshape(-1, 3).astype(np.float32)
    p.uvs = uv.reshape(-1, 2).astype(np.float32)
    base = (np.arange(n) * 4)[:, None]
    p.indices = (base + np.array([0, 1, 2, 0, 2, 3])).reshape(-1).astype(np.uint32)


def _ao_corners(opaque: np.ndarray, d: int) -> np.ndarray:
    a, sg = d // 2, (1 if d % 2 == 0 else -1)
    ua, va = (a + 1) % 3, (a + 2) % 3
    o = np.transpose(opaque, (a, ua, va))
    S, U, V = o.shape
    L = np.zeros((S, U + 2, V + 2), bool)
    if sg > 0:
        L[:-1, 1:-1, 1:-1] = o[1:]
    else:
        L[1:, 1:-1, 1:-1] = o[:-1]

    def at(du, dv):
        return L[:, 1 + du:1 + du + U, 1 + dv:1 + dv + V].astype(np.int8)

    out = np.zeros((S, U, V, 4), np.int8)
    for ci, (su, sv) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        s1, s2, cc = at(su, 0), at(0, sv), at(su, sv)
        lvl = s1 + s2 + cc
        out[..., ci] = np.where((s1 == 1) & (s2 == 1), 3, lvl)
    return out


def texture(grid: VoxelGrid, res: MeshResult, palette: Palette, ao: bool = True, pad: int | None = None) -> np.ndarray | None:
    """The PNG a piece needs for this palette: the shared area atlas, or the baked per-piece atlas."""
    if res.textured is None:
        return None
    if res.mode == "shared":
        return palette.atlas()
    return bake(grid, res, palette, ao=ao, pad=pad)


def bake(grid: VoxelGrid, res: MeshResult, palette: Palette, ao: bool = True, jitter: float | None = None,
         pad: int | None = None) -> np.ndarray | None:
    """Unique mode: paint the per-piece atlas for one palette. A tileable ground piece (res.wrap) gets a wide gutter that
    continues the tile's own pattern across its edge, and its unused atlas takes the face's mean colour: the mip levels of
    a far-off tile then blend with the tile itself, not with black or soil brown (that read as a dark grid on the lawn)."""
    p = res.textured
    if p is None:
        return None
    if pad is None:
        pad = res.pad
    k = res.k
    AW, AH = res.atlas_size
    img = np.zeros((AH, AW, 3), np.float32)
    painted = np.zeros((AH, AW), bool)
    top_mean: list = []
    lut = np.zeros((256, 3), np.float32)
    for i, r in enumerate(grid.roles[1:], start=1):
        lut[i] = palette.rgb(r)
    j = palette.jitter if jitter is None else jitter
    jit = 1.0 + (noise.hash3(grid.X, grid.Y, grid.Z, grid.seed + 7) - 0.5) * 2 * j
    data = grid.data
    transparent = np.zeros(256, bool)
    for i, r in enumerate(grid.roles[1:], start=1):
        transparent[i] = _material(palette, r).get("transparency", 0) > 0
    opaque = (data > 0) & ~transparent[data]
    t = (np.arange(k) + 0.5) / k
    tu = np.tile(t[:, None], (1, k))
    tv = np.tile(t[None, :], (k, 1))
    w = np.stack([(1 - tu) * (1 - tv), tu * (1 - tv), (1 - tu) * tv, tu * tv], -1)
    q = p.quads
    if q.shape[1] == 6:
        q = np.concatenate([q, np.ones((len(q), 1), q.dtype)], axis=1)
    for d in range(6):
        sel = np.nonzero(q[:, 0] == d)[0]
        if len(sel) == 0:
            continue
        a = d // 2
        ua, va = (a + 1) % 3, (a + 2) % 3
        roles_t = np.transpose(data, (a, ua, va))
        jit_t = np.transpose(jit, (a, ua, va))
        aoc = AO_LEVELS[_ao_corners(opaque, d)] if ao else None
        shade = DIR_SHADE[d]
        for qi in sel:
            _, s, u0, v0, du, dv, _k = (int(x) for x in q[qi])
            cells = roles_t[s, u0:u0 + du, v0:v0 + dv]
            col = lut[cells] * (jit_t[s, u0:u0 + du, v0:v0 + dv] * shade)[..., None]
            block = np.repeat(np.repeat(col, k, 0), k, 1)
            if aoc is not None:
                c4 = aoc[s, u0:u0 + du, v0:v0 + dv]
                aot = np.einsum("uvc,ijc->uivj", c4, w).reshape(du * k, dv * k)
                block = block * aot[..., None]
            block = np.transpose(block, (1, 0, 2))
            if pad:
                block = np.pad(block, ((pad, pad), (pad, pad), (0, 0)),
                               mode="wrap" if (res.wrap and d // 2 == 1 and du == grid.shape[ua] and dv == grid.shape[va]) else "edge")
            x, y = p.rects[qi]
            img[y - pad:y - pad + block.shape[0], x - pad:x - pad + block.shape[1]] = block
            if res.wrap:
                painted[y - pad:y - pad + block.shape[0], x - pad:x - pad + block.shape[1]] = True
                if d == 2:
                    top_mean.append(block.reshape(-1, 3).mean(0))
    if res.wrap and painted.any():
        img[~painted] = np.mean(top_mean, 0) if top_mean else img[painted].mean(0)
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
