"""Island far LOD (build.py farlod <Island>): one merged top-surface mesh per island, from its layouts.

From the hub most of an island is past StreamingTargetRadius, so only Persistent models show there: the shell rim and
underside, LandmarkFar and this. The island's stages and massif interior are rasterised straight down (the stage
preview rasteriser, island-local, 1 px = `px` studs) into a height and colour map, with the real textures and area
atlases. The height map is reduced into square cells (4 studs, doubling to 8, 16, 32 until the mesh is within the
triangle target, 20k by default): a high percentile of each cell, so trees, big props and walls keep a stepped
silhouette instead of averaging away; heights are quantised, equal-height cells merge greedily into top quads, and
vertical walls close every step. The texture keeps the colour detail: the top half is the raster itself at TEX_STUDS
studs per texel (grass, path, rock and ice variation, not one flat colour per cell), the bottom half one colour per
cell for the walls, sampled from the side faces of the art in that cell (rock cliffs, trunks, walls; a shaded top
colour where there are none). The result is an ordinary kit entry, FarLod_<Island>, in island-local studs (anchor =
the island origin), so upload.py, the manifest and KitLoader handle it like any unique-texture piece. It reads
whatever the layouts and the built meshes hold: rebuild it after any layout or kit change.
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
# The far mesh stands in for what the client hides from afar: the stages and the massif cells (FarLodSwap). The rim
# (role "bluff": cliffs, lips, corners, hangs) and the underside stay drawn (Persistent), so they are not rasterised
# and the far mesh stops just inside the rim.
RIM_ROLES = {"bluff"}
# Every kit face lies on the 0.25-stud lattice. The far mesh keeps off it, so none of its faces can ever be coplanar
# with a rim, lip or landmark face (zfight.py far-mesh check): tops sit OFF_LATTICE below their quantised height, the
# cell grid is shifted GRID_SHIFT (steps between cells at 16k + 0.125), and outer edges stop INSET inside the island
# boundary (1.625 in on the low side, 1.375 on the high side).
OFF_LATTICE = 0.15
GRID_SHIFT = 0.125
INSET = 1.5
FOOTPRINT = 0.5  # a 128-stud cell is part of the island when this much of it has stage or massif art
TARGET_TRIS = 20000  # default triangle target (the island's far mesh is always loaded: ReplicatedStorage.WorldLod)
TEX_STUDS = 2        # studs per texel of the top texture (768 studs -> 384 texels; a 4-stud cell is 2 x 2 texels)
SILHOUETTE = 90      # height percentile per cell: high, so a tree crown or a hut fills its cells as a block
FINE_QUANT = 1.0     # height step at 4- and 8-stud cells (2 above)
SKIRT = 8.0   # default outer skirt depth: from the top down into the rim rock (cliff tops are 0.5 below the floor,
              # the rock more than 1 stud behind the face plane stops 5 below that), hidden behind cliff and lip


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


def _gather_island(island: str, index, rim: bool = False):
    """Top-facing triangles of the stages and the massif interior (rim=False), or of the rim pieces only (rim=True:
    used to reach the far mesh's skirt down behind the rim's top)."""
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

    if rim:
        add({"palette": isl.get("palette"), "pieces": [pc for pc in isl.get("massif") or [] if pc.get("role") in RIM_ROLES]},
            [0, 0, 0])
        return isl, np.concatenate(T), np.concatenate(UV), np.concatenate(C), np.concatenate(TX), textures
    for sid, L in sorted(stages.items()):
        org = L.get("origin") or [L["cell"][0] * 128 + 64, L.get("floorY", 0), L["cell"][1] * 128 + 64]
        add({"palette": L.get("palette"), "pieces": L["pieces"]}, org)
    interior = [pc for pc in isl.get("massif") or [] if pc.get("role") not in RIM_ROLES]
    if interior:
        add({"palette": isl.get("palette"), "pieces": interior}, [0, 0, 0])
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


def _wall_extent(hc, skirt, low):
    """Per cell (lowest wall bottom, top): the vertical span its walls cover (down to lower neighbours, or the
    skirt at an outer edge). NaN where a cell is empty or has no wall."""
    ni, nj = hc.shape
    present = np.isfinite(hc)
    wlo = np.full((ni, nj), np.nan)
    for i in range(ni):
        for j in range(nj):
            if not present[i, j]:
                continue
            y = float(hc[i, j])
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                ii, jj = i + di, j + dj
                if 0 <= ii < ni and 0 <= jj < nj and present[ii, jj]:
                    lo = float(hc[ii, jj])
                else:
                    lo = y - skirt
                    if low is not None and skirt > 0 and np.isfinite(low[i, j]):
                        lo = min(lo, float(low[i, j]) - 2.0)
                if lo < y - 0.01:
                    wlo[i, j] = lo if not np.isfinite(wlo[i, j]) else min(wlo[i, j], lo)
    return wlo, hc


def _mesh(hc, colc, cell, x0, z0, skirt, tex_px, inset=INSET, low=None, top_img=None, wallc=None):
    """Top quads and skirts for cell heights hc (nan = empty), as (positions, normals, uvs, indices, image).
    Outer edges (no neighbour) stop `inset` studs inside the cell boundary, under the rim's lip, and drop a skirt
    `skirt` studs deep there, and at least 2 below the cell's lowest art (`low`), so a cell raised by a wall, a gate
    or big props still reaches down behind the rim's cliff top (0 and no `low`: none); steps between cells are
    closed down to the lower neighbour."""
    ni, nj = hc.shape  # i along x, j along z
    present = np.isfinite(hc)

    def outer(i, j, di, dj):
        ii, jj = i + di, j + dj
        return not (0 <= ii < ni and 0 <= jj < nj and present[ii, jj])
    # outer flags per cell (W, E, N, S): cells merge into one top quad only with equal height and equal flags, so a
    # quad's inset sides are whole sides
    flags = np.zeros((ni, nj), np.int64)
    for i in range(ni):
        for j in range(nj):
            if present[i, j]:
                flags[i, j] = sum(b << k for k, b in enumerate(
                    (outer(i, j, -1, 0), outer(i, j, 1, 0), outer(i, j, 0, -1), outer(i, j, 0, 1))))
    key = np.where(present, hc * 16 + flags, -1e12)

    def span(i, j):
        f = flags[i, j]
        xa, xb = x0 + i * cell + (inset if f & 1 else 0), x0 + (i + 1) * cell - (inset if f & 2 else 0)
        za, zb = z0 + j * cell + (inset if f & 4 else 0), z0 + (j + 1) * cell - (inset if f & 8 else 0)
        return xa, xb, za, zb
    # texture: tops in the left half (top_img: the raster at tex_px texels per cell; else one colour per cell); walls
    # in the right half, one tex_px x tex_px block per cell whose rows are height bands from the cell's top down to
    # its lowest wall bottom (wallc[i, j, band]: turf at the lip, rock or bark below; else a shaded cell colour)
    walls = wallc if wallc is not None else np.repeat((colc * 0.72)[:, :, None], tex_px, 2)
    wlo, whi = _wall_extent(hc, skirt, low)
    img = np.zeros((nj * tex_px, ni * tex_px * 2, 3), np.float32)
    top = top_img if top_img is not None else np.repeat(np.repeat(colc.transpose(1, 0, 2), tex_px, 0), tex_px, 1)
    img[:, :ni * tex_px] = top[:nj * tex_px, :ni * tex_px]
    # walls (ni, nj, bands, 3) -> rows j*tex_px + band, columns ni*tex_px + i*tex_px .. + tex_px
    img[:, ni * tex_px:] = np.repeat(walls.transpose(1, 2, 0, 3).reshape(nj * tex_px, ni, 3), tex_px, 1)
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
        xa, _, za, _ = span(i0, j0)
        _, xb, _, zb = span(i1 - 1, j1 - 1)
        # texture coordinates from the quad's real corners (outer edges are inset), so the top texture's detail
        # lands where it was rasterised
        ua, ub = (xa - x0) / cell * tex_px / TW, (xb - x0) / cell * tex_px / TW
        va, vb = (za - z0) / cell * tex_px / TH, (zb - z0) / cell * tex_px / TH
        # wound counter-clockwise seen from above (+Y)
        quad([(xa, y, za), (xa, y, zb), (xb, y, zb), (xb, y, za)], (0, 1, 0), [(ua, va), (ua, vb), (ub, vb), (ub, va)])

    def wall_v(i, j, y):
        lo, hi = float(wlo[i, j]), float(whi[i, j])
        t = (hi - y) / (hi - lo) if np.isfinite(lo) and hi - lo > 1e-6 else 0.5
        return (j * tex_px + 0.5 + min(max(t, 0.0), 1.0) * (tex_px - 1)) / TH

    def wall_uv(i, j, lo, y):
        # vertices in quad order: bottom, top, top, bottom
        u = (ni * tex_px + i * tex_px + tex_px / 2) / TW
        vb, vt = wall_v(i, j, lo), wall_v(i, j, y)
        return [(u, vb), (u, vt), (u, vt), (u, vb)]

    # skirts: per cell edge, from the lower side (neighbour height, or `skirt` below at an outer edge) up to the top
    for i in range(ni):
        for j in range(nj):
            if not present[i, j]:
                continue
            y = float(hc[i, j])
            xa, xb, za, zb = span(i, j)
            for di, dj, n in ((1, 0, (1, 0, 0)), (-1, 0, (-1, 0, 0)), (0, 1, (0, 0, 1)), (0, -1, (0, 0, -1))):
                out = outer(i, j, di, dj)
                if out:
                    lo = y - skirt
                    if low is not None and skirt > 0 and np.isfinite(low[i, j]):
                        lo = min(lo, float(low[i, j]) - 2.0)
                else:
                    lo = float(hc[i + di, j + dj])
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
                quad(v, n, wall_uv(i, j, lo, y))
    return (np.array(P, np.float32), np.array(N, np.float32), np.array(UV, np.float32), np.array(I, np.uint32),
            (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))


def _side_colours(tris, uvs, cols, tex, textures, x0, z0, cell, ni, nj, wlo, whi, bands):
    """Colour per cell and height band (top band first) of the side-facing art (cliff faces, trunks, walls), from each
    triangle's texel at its centroid, weighted by area, the bands spanning the cell's wall extent (wlo, whi). NaN
    where a cell has no side art; a missing band takes its nearest filled band."""
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    area = np.linalg.norm(n, axis=1) / 2
    side = (np.abs(n[:, 1]) < 0.3 * np.maximum(area * 2, 1e-9)) & (area > 1e-6)
    c = tris[side].mean(1)
    i = np.floor((c[:, 0] - x0) / cell).astype(int)
    j = np.floor((c[:, 2] - z0) / cell).astype(int)
    ok = (i >= 0) & (i < ni) & (j >= 0) & (j < nj)
    col = np.array(cols[side], float)
    tid = np.asarray(tex)[side]
    uvc = np.asarray(uvs)[side].mean(1)
    for k in np.unique(tid[tid >= 0]):
        t = textures[int(k)]
        m = tid == k
        tx = np.clip((uvc[m, 0] * t.shape[1]).astype(int), 0, t.shape[1] - 1)
        ty = np.clip((uvc[m, 1] * t.shape[0]).astype(int), 0, t.shape[0] - 1)
        col[m] = col[m] * t[ty, tx, :3] / 255.0
    i, j, col, w, yc = i[ok], j[ok], col[ok], area[side][ok], c[ok, 1]
    lo, hi = wlo[i, j], whi[i, j]
    with np.errstate(all="ignore"):
        t = np.where(np.isfinite(lo) & (hi - lo > 1e-6), (hi - yc) / (hi - lo), 0.5)
    b = np.clip((np.nan_to_num(t, nan=0.5) * bands).astype(int), 0, bands - 1)
    acc = np.zeros((ni, nj, bands, 3))
    wsum = np.zeros((ni, nj, bands))
    np.add.at(acc, (i, j, b), col * w[:, None])
    np.add.at(wsum, (i, j, b), w)
    with np.errstate(all="ignore"):
        out = np.where(wsum[..., None] > 0, acc / wsum[..., None], np.nan)
    have = wsum > 0
    for bb in range(bands):  # nearest filled band
        miss = ~have[:, :, bb]
        best = np.full((ni, nj), np.inf)
        for o in range(bands):
            d = abs(o - bb)
            use = miss & have[:, :, o] & (d < best)
            out[use, bb] = out[use, o]
            best = np.where(use, d, best)
    return out


def _top_texture(rgb, height, colc, k, tex_px, ni, nj):
    """The raster colour at tex_px texels per cell (cell = k raster px), empty pixels filled with their cell's mean
    colour, so bilinear filtering never pulls black in at the edges."""
    H, W = nj * k, ni * k
    r = rgb[:H, :W].copy()
    empty = ~np.isfinite(height[:H, :W])
    fill = np.repeat(np.repeat(colc.transpose(1, 0, 2), k, 0), k, 1)
    r[empty] = fill[empty]
    f = k // tex_px
    return r.reshape(nj * tex_px, f, ni * tex_px, f, 3).mean((1, 3))


def build(island: str, target_tris: int = TARGET_TRIS, px: float = 1.0, quant: float | None = None,
          skirt: float = SKIRT, inset: float = INSET, write: bool = True) -> dict:
    index = scene.piece_index()
    isl, tris, uvs, cols, tex, textures = _gather_island(island, index)
    x0 = z0 = -MARGIN + GRID_SHIFT
    W = H = int((ISLAND + 2 * MARGIN) / px)
    rgb, height = _raster_top(tris, uvs, cols, tex, textures, px, x0, z0, W, H)
    has_rim = any(pc.get("role") in RIM_ROLES for pc in isl.get("massif") or [])
    rim_h = _raster_top(*_gather_island(island, index, rim=True)[1:], px, x0, z0, W, H)[1] if has_rim else None
    # the island's footprint: 128-stud cells mostly covered by stage or massif art. Pieces hanging outside it (rim
    # waterfalls, jetties, bridges) are left out, so the far mesh ends at the rim and never pokes through the cliffs
    k128 = int(128 / px)
    m0 = int(round(MARGIN / px))
    foot = np.zeros((ISLAND // 128, ISLAND // 128), bool)
    for c in range(foot.shape[0]):
        for r in range(foot.shape[1]):
            blk = height[m0 + r * k128:m0 + (r + 1) * k128, m0 + c * k128:m0 + (c + 1) * k128]
            foot[c, r] = np.isfinite(blk).mean() >= FOOTPRINT
    for cell in (4, 8, 16, 32):
        k = int(cell / px)
        ni, nj = W // k, H // k
        hb = height[:nj * k, :ni * k].reshape(nj, k, ni, k).transpose(2, 0, 3, 1).reshape(ni, nj, k * k)
        cb = rgb[:nj * k, :ni * k].reshape(nj, k, ni, k, 3).transpose(2, 0, 3, 1, 4).reshape(ni, nj, k * k, 3)
        cover = np.isfinite(hb).mean(2)
        q = quant if quant is not None else (FINE_QUANT if cell <= 8 else 2.0)
        with np.errstate(all="ignore"):
            hc = np.nanpercentile(np.where(np.isfinite(hb), hb, np.nan), SILHOUETTE if cell <= 8 else 75, axis=2)
        hc = np.where(cover >= 0.25, np.round(hc / q) * q - OFF_LATTICE, np.nan)
        cx = (x0 + (np.arange(ni) + 0.5) * cell) // 128
        cz = (z0 + (np.arange(nj) + 0.5) * cell) // 128
        inside = np.zeros((ni, nj), bool)
        for a in range(ni):
            for b in range(nj):
                c, r = int(cx[a]), int(cz[b])
                inside[a, b] = 0 <= c < foot.shape[0] and 0 <= r < foot.shape[1] and foot[c, r]
        hc = np.where(inside, hc, np.nan)
        w = np.isfinite(hb)[..., None]
        colc = (cb * w).sum(2) / np.maximum(w.sum(2), 1)
        with np.errstate(all="ignore"):
            low = np.nanmin(np.where(np.isfinite(hb), hb, np.nan), axis=2)
            if rim_h is not None:  # the skirt also reaches 1 below the lowest rim top in the cell
                rb = rim_h[:nj * k, :ni * k].reshape(nj, k, ni, k).transpose(2, 0, 3, 1).reshape(ni, nj, k * k)
                rl = np.nanmin(np.where(np.isfinite(rb), rb, np.nan), axis=2) + 1.0
                low = np.where(np.isfinite(rl), np.fmin(low, rl), low)
        tex_px = max(1, int(cell // TEX_STUDS))
        top_img = _top_texture(rgb, height, colc, k, tex_px, ni, nj) if k % tex_px == 0 else None
        wlo, whi = _wall_extent(hc, skirt, low)
        sidec = _side_colours(tris, uvs, cols, tex, textures, x0, z0, cell, ni, nj, wlo, whi, tex_px)
        wallc = np.where(np.isfinite(sidec), sidec, (colc * 0.72)[:, :, None, :])
        P, N, UV, I, img = _mesh(hc, colc, cell, x0, z0, skirt, tex_px=tex_px, inset=inset, low=low,
                                 top_img=top_img, wallc=wallc)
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
        "spec": {"cellStuds": cell, "pxStuds": px, "heightStep": q, "silhouette": SILHOUETTE if cell <= 8 else 75,
                 "texStuds": TEX_STUDS, "skirt": skirt, "inset": inset,
                 "offLattice": OFF_LATTICE, "gridShift": GRID_SHIFT, "footprint": foot.T.astype(int).tolist(),
                 "targetTris": target_tris},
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
