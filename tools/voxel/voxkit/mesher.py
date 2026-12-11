"""Greedy mesher + texture baker.

mesh(grid, ...) merges visible faces by geometry only and lays every merged quad out in a texture atlas.
bake(grid, layout, palette) paints that atlas for one palette: per-voxel colour, per-voxel brightness jitter,
a slight top/side/bottom shade and soft corner AO. The quad layout depends only on the geometry, so every palette
variant of an asset shares one mesh and one UV layout; only the PNG changes.

Why bake per voxel instead of one flat colour per quad: the pack's look comes from per-voxel tone jitter, which a
colour-per-quad mesh cannot show without splitting every quad back into single voxels (10x the triangles).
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
from . import noise

HERE = os.path.dirname(os.path.abspath(__file__))
DIR_SHADE = {0: 0.89, 1: 0.89, 2: 1.0, 3: 0.76, 4: 0.94, 5: 0.94}  # +X -X +Y -Y +Z -Z (baked, Roblox lights on top)
AO_LEVELS = np.array([1.0, 0.88, 0.79, 0.70])  # 0..3 occluders at a face corner
MAX_ATLAS = 1024  # Roblox renders textures at most 1024 px

_lib = None


def _load_lib():
    """Compile greedy.c once per machine into a cache dir; fall back to Python if there is no compiler."""
    global _lib
    if _lib is not None:
        return _lib or None
    src = os.path.join(HERE, "csrc", "greedy.c")
    cache = os.environ.get("VOXKIT_CACHE", os.path.join(tempfile.gettempdir(), "voxkit"))
    os.makedirs(cache, exist_ok=True)
    so = os.path.join(cache, f"greedy_{int(os.path.getmtime(src))}.so")
    try:
        if not os.path.exists(so):
            tmp = so + f".{os.getpid()}.tmp"
            subprocess.check_call(["gcc", "-O2", "-shared", "-fPIC", "-o", tmp, src],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            os.replace(tmp, so)  # atomic, safe with parallel builders
        lib = ctypes.CDLL(so)
        lib.greedy.restype = ctypes.c_int
        lib.greedy.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int,
                               ctypes.c_int, ctypes.c_void_p, ctypes.c_int]
        _lib = lib
    except Exception as e:  # pragma: no cover
        print(f"[voxkit] C mesher unavailable ({e}); using the slower Python mesher", file=sys.stderr)
        _lib = False
    return _lib or None


def _greedy_py(mask, occ, closed):
    W, H, D = mask.shape
    dims = (W, H, D)
    quads = []
    for d in range(6):
        a, sg = d // 2, (1 if d % 2 == 0 else -1)
        ua, va = (a + 1) % 3, (a + 2) % 3
        m = np.transpose(mask, (a, ua, va))
        o = np.transpose(occ, (a, ua, va))
        nb = np.zeros_like(o)
        if sg > 0:
            nb[:-1] = o[1:]
            nb[-1] = bool((closed >> d) & 1)
        else:
            nb[1:] = o[:-1]
            nb[0] = bool((closed >> d) & 1)
        vis = m & ~nb
        for s in range(dims[a]):
            m2 = vis[s].copy()
            if not m2.any():
                continue
            U, V = m2.shape
            for u in range(U):
                v = 0
                while v < V:
                    if not m2[u, v]:
                        v += 1
                        continue
                    dv = 1
                    while v + dv < V and m2[u, v + dv]:
                        dv += 1
                    du = 1
                    while u + du < U and m2[u + du, v:v + dv].all():
                        du += 1
                    m2[u:u + du, v:v + dv] = False
                    quads.append((d, s, u, v, du, dv))
                    v += dv
    return np.array(quads, dtype=np.int32).reshape(-1, 6)


def greedy(mask: np.ndarray, occ: np.ndarray, closed: int = 0) -> np.ndarray:
    lib = _load_lib()
    if lib is None:
        return _greedy_py(mask, occ, closed)
    m = np.ascontiguousarray(mask, dtype=np.uint8)
    o = np.ascontiguousarray(occ, dtype=np.uint8)
    W, H, D = m.shape
    cap = max(1024, int(m.sum()) * 6 + 16)
    out = np.zeros(cap * 6, dtype=np.int32)
    n = lib.greedy(m.ctypes.data, o.ctypes.data, W, H, D, int(closed), out.ctypes.data, cap)
    if n < 0:
        raise RuntimeError("greedy mesher overflow")
    return out[:n * 6].reshape(n, 6).copy()


CLOSED_BITS = {"+x": 1, "-x": 2, "+y": 4, "-y": 8, "+z": 16, "-z": 32}


@dataclass
class Part:
    """One MeshPart's worth of geometry."""
    name: str
    material: str
    textured: bool
    role: str | None  # untextured parts take their colour from this role
    quads: np.ndarray
    transparency: float = 0.0
    # filled by layout()
    rects: np.ndarray | None = None  # per quad: x, y (interior origin in atlas texels)
    positions: np.ndarray | None = None
    normals: np.ndarray | None = None
    uvs: np.ndarray | None = None
    indices: np.ndarray | None = None

    @property
    def tris(self) -> int:
        return int(len(self.quads) * 2)


@dataclass
class MeshResult:
    parts: list[Part]
    k: int  # texels per voxel edge
    atlas_size: tuple[int, int]  # (width, height)
    voxel: float
    grid_shape: tuple[int, int, int]
    bounds_min: np.ndarray = field(default_factory=lambda: np.zeros(3))
    bounds_max: np.ndarray = field(default_factory=lambda: np.zeros(3))

    @property
    def tris(self) -> int:
        return sum(p.tris for p in self.parts)

    @property
    def textured(self) -> Part | None:
        return next((p for p in self.parts if p.textured), None)


def _pack(sizes: list[tuple[int, int]], width: int):
    """Shelf packer: tallest first. Returns positions and used height, or None if a rect is wider than the atlas."""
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


def mesh(grid: VoxelGrid, materials: dict[str, dict], voxel: float, closed: tuple[str, ...] = (), k: int = 4,
         pad: int = 1, name: str = "Asset") -> MeshResult:
    """Mesh a grid. materials maps base role name -> {"material", "transparency"} (from the palette); roles with
    the default SmoothPlastic material share one textured part, every other role becomes its own flat-colour part."""
    data = grid.data
    closed_bits = sum(CLOSED_BITS[c] for c in closed)
    role_mat = {}
    for i, r in enumerate(grid.roles[1:], start=1):
        role_mat[i] = materials.get(r.split(".")[0], {"material": "SmoothPlastic"})
    transparent = np.zeros(256, bool)
    for i, m in role_mat.items():
        transparent[i] = m.get("transparency", 0) > 0
    solid = data > 0
    opaque = solid & ~transparent[data]

    parts: list[Part] = []
    base_ids = [i for i, m in role_mat.items() if m.get("material", "SmoothPlastic") == "SmoothPlastic"]
    if base_ids:
        mask = np.isin(data, base_ids)
        q = greedy(mask, opaque, closed_bits)
        if len(q):
            parts.append(Part(name, "SmoothPlastic", True, None, q))
    for i, m in role_mat.items():
        if i in base_ids:
            continue
        mask = data == i
        if not mask.any():
            continue
        q = greedy(mask, opaque | mask, closed_bits)
        if len(q):
            role = grid.roles[i]
            pname = f"{name}_{role.replace('.', '_').title().replace('_', '')}"
            parts.append(Part(pname, m.get("material", "SmoothPlastic"), False, role, q,
                              transparency=float(m.get("transparency", 0))))

    # atlas layout for the textured part, shrinking texel density until it fits 1024
    tex = next((p for p in parts if p.textured), None)
    atlas = (0, 0)
    if tex is not None:
        while True:
            sizes = [(int(qq[4]) * k + 2 * pad, int(qq[5]) * k + 2 * pad) for qq in tex.quads]
            area = sum(w * h for w, h in sizes)
            width = max(64, _pow2(int(np.ceil(np.sqrt(area * 1.15)))))
            width = max(width, _pow2(max(w for w, _ in sizes)))
            placed = None
            while width <= MAX_ATLAS:
                pos, used = _pack(sizes, width)
                if pos is not None and used <= width:
                    placed = (pos, used)
                    break
                width *= 2
            if placed is not None:
                pos, used = placed
                height = max(64, _pow2(used))
                break
            if k == 1:
                raise RuntimeError(f"{name}: surface too large for a 1024 atlas even at 1 texel per voxel; split it")
            k -= 1
        tex.rects = np.array([(x + pad, y + pad) for x, y in pos], dtype=np.int32)
        atlas = (width, height)

    W, H, D = grid.shape
    origin = np.array([W / 2.0, 0.0, D / 2.0])
    for p in parts:
        _geometry(p, origin, voxel, k, atlas)
    allpos = np.concatenate([p.positions for p in parts]) if parts else np.zeros((1, 3))
    res = MeshResult(parts, k, atlas, voxel, grid.shape, allpos.min(0), allpos.max(0))
    return res


def _geometry(p: Part, origin, voxel, k, atlas):
    q = p.quads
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
        s, u0, v0, du, dv = (q[sel, i].astype(np.float64) for i in range(1, 6))
        c = s + (1 if sg > 0 else 0)
        cu = [u0, u0 + du, u0 + du, u0]
        cv = [v0, v0, v0 + dv, v0 + dv]
        order = [0, 1, 2, 3] if sg > 0 else [0, 3, 2, 1]
        for j, ci in enumerate(order):
            pos[sel, j, a] = c
            pos[sel, j, ua] = cu[ci]
            pos[sel, j, va] = cv[ci]
            if p.textured:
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
    """For direction d, per voxel (in (s, u, v) order) the AO level 0..3 at its face's 4 corners
    (u-,v-), (u+,v-), (u-,v+), (u+,v+)."""
    a, sg = d // 2, (1 if d % 2 == 0 else -1)
    ua, va = (a + 1) % 3, (a + 2) % 3
    o = np.transpose(opaque, (a, ua, va))
    S, U, V = o.shape
    L = np.zeros((S, U + 2, V + 2), bool)  # layer in front of each face, padded in u and v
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
        lvl = np.where((s1 == 1) & (s2 == 1), 3, lvl)
        out[..., ci] = lvl
    return out


def bake(grid: VoxelGrid, res: MeshResult, palette: Palette, ao: bool = True, jitter: float | None = None,
         pad: int = 1) -> np.ndarray | None:
    """Paint the atlas for one palette. Returns uint8 RGB (H, W, 3) or None if the asset has no textured part."""
    p = res.textured
    if p is None:
        return None
    k = res.k
    AW, AH = res.atlas_size
    img = np.zeros((AH, AW, 3), np.float32)
    lut = np.zeros((256, 3), np.float32)
    for i, r in enumerate(grid.roles[1:], start=1):
        lut[i] = palette.rgb(r)
    j = palette.jitter if jitter is None else jitter
    jit = 1.0 + (noise.hash3(grid.X, grid.Y, grid.Z, grid.seed + 7) - 0.5) * 2 * j
    data = grid.data
    solid = data > 0
    transparent = np.zeros(256, bool)
    for i, r in enumerate(grid.roles[1:], start=1):
        transparent[i] = palette.material(r).get("transparency", 0) > 0
    opaque = solid & ~transparent[data]

    # sub-texel bilinear weights inside one voxel face (k x k)
    t = (np.arange(k) + 0.5) / k
    tu = np.tile(t[:, None], (1, k))  # [iu, iv]
    tv = np.tile(t[None, :], (k, 1))
    w = np.stack([(1 - tu) * (1 - tv), tu * (1 - tv), (1 - tu) * tv, tu * tv], -1)  # (k, k, 4)

    q = p.quads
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
            _, s, u0, v0, du, dv = (int(x) for x in q[qi])
            cells = roles_t[s, u0:u0 + du, v0:v0 + dv]
            col = lut[cells] * (jit_t[s, u0:u0 + du, v0:v0 + dv] * shade)[..., None]  # (du, dv, 3)
            block = np.repeat(np.repeat(col, k, 0), k, 1)  # (du*k, dv*k, 3)
            if aoc is not None:
                c4 = aoc[s, u0:u0 + du, v0:v0 + dv]  # (du, dv, 4)
                aot = np.einsum("uvc,ijc->uivj", c4, w).reshape(du * k, dv * k)
                block = block * aot[..., None]
            block = np.transpose(block, (1, 0, 2))  # atlas rows run along v
            if pad:
                block = np.pad(block, ((pad, pad), (pad, pad), (0, 0)), mode="edge")
            x, y = p.rects[qi]
            img[y - pad:y - pad + block.shape[0], x - pad:x - pad + block.shape[1]] = block
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
