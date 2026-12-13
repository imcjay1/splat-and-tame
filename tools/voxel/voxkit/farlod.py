"""Island far LOD (build.py farlod <Island>): one coarse, merged top-surface mesh per island, from its layouts.

From the hub most of an island is past StreamingTargetRadius (448), so only Persistent models show there: the shell
underside, LandmarkFar and this. The island's stages, massif and chunks are rasterised straight down (the stage
preview rasteriser, island-local, 1 px = `px` studs) into a height and colour map. That map is averaged into square
cells, heights are quantised, equal-height cells merge greedily into top quads, and vertical skirts close every
drop (down to the lower neighbour, or `skirt` studs at the island edge). Cell size starts at 4 studs and doubles
until the mesh is within the triangle target. One texture: each cell's colour (top), and a shaded copy for the
walls. The result is an ordinary kit entry, FarLod_<Island>, in island-local studs (anchor = the island origin), so
upload.py, the manifest and KitLoader handle it like any unique-texture piece.
"""
from __future__ import annotations

import ctypes
import hashlib
import json
import os

import numpy as np
from PIL import Image

from . import clib, export, kit, layoutfmt, palette as palmod, scene
from .mesher import MeshResult, Part

ISLAND = 640  # 5 x 5 cells of 128
MARGIN = 64   # bluffs and rim falls hang outside the grid


def _raster_top(tris, uvs, cols, tex, textures, px, x0, z0, W, H):
    """Straight-down raster: (rgb float image, top height map with nan where empty)."""
    lib = clib.load("raster")
    if lib is None:
        raise SystemExit("farlod needs gcc (voxkit/csrc/raster.c)")
    lib.raster.restype = None
    out = np.zeros((H, W, 3), np.float32)
    zbuf = np.full((H, W), np.inf, np.float32)
    sx = (tris[..., 0] - x0) / px
    sy = (tris[..., 2] - z0) / px
    xy = np.stack([sx, sy], -1).astype(np.float32)
    z = (-tris[..., 1]).astype(np.float32)  # nearer = higher
    textures = textures or [np.full((1, 1, 3), 255, np.uint8)]
    packed = np.concatenate([np.ascontiguousarray(t, dtype=np.uint8).reshape(-1) for t in textures])
    sizes = [t.shape[0] * t.shape[1] * 3 for t in textures]
    toff = np.array([0] + list(np.cumsum(sizes)[:-1]), dtype=np.int64)
    tws = np.array([t.shape[1] for t in textures], dtype=np.int32)
    ths = np.array([t.shape[0] for t in textures], dtype=np.int32)
    a = [np.ascontiguousarray(v) for v in (xy, z, uvs.astype(np.float32), cols.astype(np.float32),
                                           tex.astype(np.int32), packed, toff, tws, ths)]
    lib.raster(ctypes.c_int(len(z)), *[ctypes.c_void_p(v.ctypes.data) for v in a],
               ctypes.c_void_p(out.ctypes.data), ctypes.c_void_p(zbuf.ctypes.data), ctypes.c_int(W), ctypes.c_int(H))
    h = np.where(np.isfinite(zbuf), -zbuf, np.nan)
    return out, h


def _gather_island(island: str, index):
    isl, stages = layoutfmt.load_island(island)
    T, UV, C, TX, textures = [], [], [], [], []

    def add(layout, offset):
        # zfight.py nudges (at most 0.1 studs, already in p) are left out: they only part coplanar faces, and at
        # 16-stud cells they would flip quantised heights and force a re-upload for nothing
        pcs = []
        for pc in layout["pieces"]:
            nd = pc.get("nudge")
            pcs.append(dict(pc, p=[pc["p"][i] - nd[i] for i in range(3)]) if nd else pc)
        layout = dict(layout, pieces=pcs)
        t, n, uv, c, tx, texs, _, _, _ = scene.gather(layout, index)
        keep = n[:, 1] > -0.05  # nothing seen from above faces down
        base = len(textures)
        T.append(t[keep] + np.asarray(offset, float))
        UV.append(uv[keep])
        C.append(c[keep])
        TX.append(np.where(tx[keep] >= 0, tx[keep] + base, -1))
        textures.extend(texs)

    for sid, L in sorted(stages.items()):
        org = L.get("origin") or [L["cell"][0] * 128 + 64, L.get("floorY", 0), L["cell"][1] * 128 + 64]
        add({"palette": L.get("palette"), "pieces": L["pieces"]}, org)
    if isl.get("massif"):
        add({"palette": isl.get("palette"), "pieces": isl["massif"]}, [0, 0, 0])
    for ch in isl.get("chunks") or []:
        add({"palette": ch.get("palette") or isl.get("palette"), "pieces": ch["pieces"]}, ch["origin"])
    return isl, np.concatenate(T), np.concatenate(UV), np.concatenate(C), np.concatenate(TX), textures


def _greedy(mask: np.ndarray, key: np.ndarray) -> list[tuple[int, int, int, int]]:
    """Rectangles (i0, j0, i1, j1) covering mask, each of one key value."""
    used = ~mask.copy()
    out = []
    ni, nj = mask.shape
    for i in range(ni):
        for j in range(nj):
            if used[i, j]:
                continue
            k = key[i, j]
            j1 = j + 1
            while j1 < nj and not used[i, j1] and key[i, j1] == k:
                j1 += 1
            i1 = i + 1
            while i1 < ni and (~used[i1, j:j1]).all() and (key[i1, j:j1] == k).all():
                i1 += 1
            used[i:i1, j:j1] = True
            out.append((i, j, i1, j1))
    return out


def _mesh(hc, colc, cell, x0, z0, skirt, tex_px):
    """Top quads and skirts for cell heights hc (nan = empty), as (positions, normals, uvs, indices, image)."""
    ni, nj = hc.shape  # i along x, j along z
    present = np.isfinite(hc)
    key = np.where(present, hc, -1e9)
    # texture: top colours left half, shaded walls right half, tex_px texels per cell
    img = np.zeros((nj * tex_px, ni * tex_px * 2, 3), np.float32)
    top = np.repeat(np.repeat(colc.transpose(1, 0, 2), tex_px, 0), tex_px, 1)
    img[:, :ni * tex_px] = top
    img[:, ni * tex_px:] = top * 0.72
    TW, TH = img.shape[1], img.shape[0]
    P, N, UV, I = [], [], [], []

    def quad(v, n, uv):
        b = len(P)
        P.extend(v)
        N.extend([n] * 4)
        UV.extend(uv)
        I.extend([b, b + 1, b + 2, b, b + 2, b + 3])

    for i0, j0, i1, j1 in _greedy(present, key):
        y = float(hc[i0, j0])
        xa, xb = x0 + i0 * cell, x0 + i1 * cell
        za, zb = z0 + j0 * cell, z0 + j1 * cell
        ua, ub = (i0 * tex_px + 0.5) / TW, (i1 * tex_px - 0.5) / TW
        va, vb = (j0 * tex_px + 0.5) / TH, (j1 * tex_px - 0.5) / TH
        # wound counter-clockwise seen from above (+Y)
        quad([(xa, y, za), (xa, y, zb), (xb, y, zb), (xb, y, za)], (0, 1, 0), [(ua, va), (ua, vb), (ub, vb), (ub, va)])

    def wall_uv(i, j):
        u = (ni * tex_px + i * tex_px + tex_px / 2) / TW
        v = (j * tex_px + tex_px / 2) / TH
        return [(u, v)] * 4

    # skirts: per cell edge, from the lower side (neighbour height or the skirt bottom) up to this cell's top
    for i in range(ni):
        for j in range(nj):
            if not present[i, j]:
                continue
            y = float(hc[i, j])
            xa, xb = x0 + i * cell, x0 + (i + 1) * cell
            za, zb = z0 + j * cell, z0 + (j + 1) * cell
            for di, dj, n in ((1, 0, (1, 0, 0)), (-1, 0, (-1, 0, 0)), (0, 1, (0, 0, 1)), (0, -1, (0, 0, -1))):
                ii, jj = i + di, j + dj
                inside = 0 <= ii < ni and 0 <= jj < nj and present[ii, jj]
                lo = float(hc[ii, jj]) if inside else y - skirt
                if lo >= y - 0.01:
                    continue
                if di == 1:
                    v = [(xb, lo, za), (xb, y, za), (xb, y, zb), (xb, lo, zb)]
                elif di == -1:
                    v = [(xa, lo, zb), (xa, y, zb), (xa, y, za), (xa, lo, za)]
                elif dj == 1:
                    v = [(xb, lo, zb), (xb, y, zb), (xa, y, zb), (xa, lo, zb)]
                else:
                    v = [(xa, lo, za), (xa, y, za), (xb, y, za), (xb, lo, za)]
                quad(v, n, wall_uv(i, j))
    return (np.array(P, np.float32), np.array(N, np.float32), np.array(UV, np.float32), np.array(I, np.uint32),
            (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))


def build(island: str, target_tris: int = 6000, px: float = 1.0, quant: float = 2.0, skirt: float = 24.0,
          write: bool = True) -> dict:
    index = scene.piece_index()
    isl, tris, uvs, cols, tex, textures = _gather_island(island, index)
    x0 = z0 = -MARGIN
    W = H = int((ISLAND + 2 * MARGIN) / px)
    rgb, height = _raster_top(tris, uvs, cols, tex, textures, px, x0, z0, W, H)
    for cell in (4, 8, 16, 32):
        k = int(cell / px)
        ni, nj = W // k, H // k
        hb = height[:nj * k, :ni * k].reshape(nj, k, ni, k).transpose(2, 0, 3, 1).reshape(ni, nj, k * k)
        cb = rgb[:nj * k, :ni * k].reshape(nj, k, ni, k, 3).transpose(2, 0, 3, 1, 4).reshape(ni, nj, k * k, 3)
        cover = np.isfinite(hb).mean(2)
        with np.errstate(all="ignore"):
            hc = np.nanpercentile(np.where(np.isfinite(hb), hb, np.nan), 75, axis=2)
        hc = np.where(cover >= 0.25, np.round(hc / quant) * quant, np.nan)
        w = np.isfinite(hb)[..., None]
        colc = (cb * w).sum(2) / np.maximum(w.sum(2), 1)
        P, N, UV, I, img = _mesh(hc, colc, cell, x0, z0, skirt, tex_px=max(2, 16 // cell * 2))
        if len(I) // 3 <= target_tris:
            break
    ntri = len(I) // 3
    name = f"FarLod_{island}"
    pal = str(isl.get("palette") or f"{island}_a").lower()
    part = Part(name, "SmoothPlastic", True, None, np.zeros((ntri // 2, 7), np.int32))
    part.positions, part.normals, part.uvs, part.indices = P, N, UV, I
    lo, hi = P.min(0), P.max(0)
    res = MeshResult([part], 1, (img.shape[1], img.shape[0]), 1.0, (0, 0, 0), lo, hi)
    entry = {
        "name": name, "kitId": name, "def": "tools/voxel/voxkit/farlod.py", "variant": None, "group": "farlod",
        "category": "farlod", "example": False, "tier": "T", "texture": "unique", "textureReason": "baked island map",
        "tags": ["farlod"], "solid": False, "island": island, "palettes": [pal], "voxelSize": 1.0,
        "voxels": [int(hi[0] - lo[0]), int(hi[1] - lo[1]), int(hi[2] - lo[2])], "span": int((hi - lo).max()),
        "footprintStuds": [round(float(v), 4) for v in (hi - lo)], "meshSizeStuds": [round(float(v), 4) for v in (hi - lo)],
        # authored island-local: the anchor is the island origin, so centre and pivot are island-local too
        "pivotOffset": [round(float(-c), 4) for c in (lo + hi) / 2], "groundY": None, "closedSides": [],
        "tris": ntri, "budget": target_tris, "overBudget": ntri > target_tris, "voxelCount": 0, "roles": [],
        "atlas": {"width": img.shape[1], "height": img.shape[0], "texelsPerVoxel": 0, "cellStuds": cell},
        "parts": [{"name": name, "material": "SmoothPlastic", "textured": True, "tris": ntri, "transparency": 0,
                   "role": None, "size": [round(float(v), 4) for v in (hi - lo)],
                   "centre": [round(float(v), 4) for v in (lo + hi) / 2], "colour": None}],
        "collision": [], "collisionMode": "none", "collisionLimit": 0,
        "spec": {"cellStuds": cell, "pxStuds": px, "heightStep": quant, "skirt": skirt, "targetTris": target_tris},
        "sockets": None, "files": {},
    }
    if write:
        mdir, tdir = os.path.join(kit.KIT, "meshes"), os.path.join(kit.KIT, "textures")
        os.makedirs(mdir, exist_ok=True)
        os.makedirs(tdir, exist_ok=True)
        glb = os.path.join(mdir, f"{name}.glb")
        export.write_glb(glb, res, palmod.load(pal), img, name, embed=True)
        tp = os.path.join(tdir, f"{name}__{pal}.png")
        Image.fromarray(img, "RGB").save(tp, optimize=True)
        entry["files"] = {"glb": os.path.relpath(glb, kit.REPO), f"texture:{pal}": os.path.relpath(tp, kit.REPO)}
        entry["glbHash"] = hashlib.sha1(open(glb, "rb").read()).hexdigest()[:16]
        entry["geometryHash"] = hashlib.sha1(P.tobytes() + UV.tobytes()).hexdigest()[:16]
        entry["textureHash"] = {pal: hashlib.sha1(img.tobytes()).hexdigest()[:16]}
        path = os.path.join(kit.KIT, "entries", f"{name}.json")
        with open(path, "w") as f:
            json.dump(entry, f, indent=1)
            f.write("\n")
    return entry
