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


# ---------------------------------------------------------------- v4 (render5, 13 Dec 2026)
# The review of v112 found the far meshes still blocky and smeared: 8-stud boxes, walls one colour per band (so a tall
# massif face read as one plain pink block), tops at 2 studs a texel stretched across them. Now:
#   - a 4-stud grid everywhere; cells within FACING_BAND studs of the hub-facing edge keep their own height (the
#     silhouette the hub sees), the rest take their 8-stud block's height (they merge into 8-stud tops);
#   - one 1024 x 1024 texture: the tops at 1 stud a texel from the real top-down render, and every wall gets its own
#     atlas rectangle filled from a side render of the art right behind it (cliff strata, trunks, wall paint) at
#     WALL_STUDS a texel; walls along a line that share their height range are merged first.
FACING_BANDS = (160, 128, 96, 64, 0)  # studs of full 4-stud detail at the hub-facing side, widest that fits
WALL_WINDOW = 8.0   # side faces within this many studs behind a wall plane paint it
ATLAS = 1024


def _hub_direction(island: str) -> np.ndarray:
    """Unit xz vector (island-local) from the island centre toward the hub at the world origin."""
    try:
        from . import stagecfg
        o = stagecfg.island_origins().get(island)
    except Exception:  # noqa: BLE001 - a missing config only loses the facing detail
        o = None
    if not o:
        return np.array([0.0, 1.0])
    d = -np.array([o[0] + ISLAND / 2, o[2] + ISLAND / 2], float)
    n = np.linalg.norm(d)
    return d / n if n > 1e-6 else np.array([0.0, 1.0])


# ---------------------------------------------------------------- render6 (13 Dec 2026): break the slabs
# The review of v118 still saw striped slabs with flat faces and straight edges from the spawns. Three changes, all
# deterministic (seeded by the island) and all inside the far mesh, so the rim clip and the far-lod check are untouched:
#   LUMP     the top silhouette rises and falls with low-frequency noise: up to LUMP_EDGE studs within LUMP_BAND of a
#            drop or the island edge (the outline the hub sees), LUMP_TOP over plateau tops;
#   TAPER    every inside drop of more than TAPER_MIN studs gets a ledge TAPER_DEPTH deep whose depth changes every
#            TAPER_BLOCK studs along the wall, so a cliff face steps in and out instead of standing as one flat plane;
#   both are whole blocks (per-cell noise stopped the greedy merge: 75k triangles) and only on the FRONT_SHARE of the
#   island the hub sees; the facing band of 4-stud cells gives way to them (about 20k triangles each);
#   WAVE     the wall texture's rows are shifted up and down by noise along the wall and their brightness jitters, so
#            the strata from the side render wave instead of running ruler-straight.
LUMP_EDGE = 12.0
LUMP_TOP = 0.0     # plateau tops stay flat (they merge into big quads; lumps there cost triangles, not outline)
LUMP_BLOCK = 32.0  # lumps change every 32 studs and ledges every 16 (whole blocks, so tops keep merging)
LUMP_BAND = 16.0
LUMP_SCALE = 48.0   # studs per noise cell
TAPER_MIN = 12.0
FRONT_SHARE = 0.6  # share of the island's depth, from the hub side, that gets LUMP and TAPER
TAPER_STEPS = 1
TAPER_BLOCK = 16.0
TAPER_DEPTH = (4.0, 10.0)  # studs a ledge steps down, chosen per block
WAVE_AMP = 2.5      # studs of vertical wave in the wall bands
WAVE_SCALE = 14.0
WAVE_SHADE = 0.10   # +- brightness jitter


def _vnoise(x, z, scale, seed):
    """Smooth value noise in [-1, 1] at (x, z), one random value per `scale`-stud lattice point."""
    def h(ix, iz):
        v = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
        v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((v ^ (v >> 16)) & 0xFFFF) / 32767.5 - 1.0
    fx, fz = np.asarray(x, float) / scale, np.asarray(z, float) / scale
    ix, iz = np.floor(fx).astype(np.int64), np.floor(fz).astype(np.int64)
    tx, tz = fx - ix, fz - iz
    tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
    a, b = h(ix, iz), h(ix + 1, iz)
    c, d = h(ix, iz + 1), h(ix + 1, iz + 1)
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz


def _break_up(hc, cell, x0, z0, q, seed, front=None):
    """LUMP and TAPER (see above) on a filled 4-stud height grid."""
    ni, nj = hc.shape
    f = np.isfinite(hc)
    X, Z = np.meshgrid(x0 + (np.arange(ni) + 0.5) * cell, z0 + (np.arange(nj) + 0.5) * cell, indexing="ij")
    # distance (in cells) to the nearest drop of 6+ studs or the edge, up to the band
    pad = np.pad(np.where(f, hc, -1e9), 1, constant_values=-1e9)
    nbmin = np.minimum.reduce([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]])
    edge = f & (hc - nbmin > 6)
    dist = np.where(edge, 0.0, np.inf)
    for _ in range(int(LUMP_BAND / cell) + 1):
        pd = np.pad(dist, 1, constant_values=np.inf)
        dist = np.minimum(dist, np.minimum.reduce([pd[:-2, 1:-1], pd[2:, 1:-1], pd[1:-1, :-2], pd[1:-1, 2:]]) + 1)
    w = np.clip(1 - dist * cell / LUMP_BAND, 0, 1)
    amp = LUMP_TOP + (LUMP_EDGE - LUMP_TOP) * w
    # noise sampled at LUMP_BLOCK centres, so a lump is a whole block (the 4-stud cells inside it stay equal)
    BX = (np.floor((X - x0) / LUMP_BLOCK) + 0.5) * LUMP_BLOCK + x0
    BZ = (np.floor((Z - z0) / LUMP_BLOCK) + 0.5) * LUMP_BLOCK + z0
    n = _vnoise(BX, BZ, LUMP_SCALE, seed) * 0.7 + _vnoise(BX, BZ, LUMP_SCALE / 3, seed + 7) * 0.3
    # the band weight too, per block (its largest cell), so it does not split the block
    wb = {}
    keyx, keyz = ((BX - x0) // LUMP_BLOCK).astype(int), ((BZ - z0) // LUMP_BLOCK).astype(int)
    for a, b, v in zip(keyx.ravel(), keyz.ravel(), w.ravel()):
        wb[(a, b)] = max(wb.get((a, b), 0.0), v)
    wB = np.vectorize(lambda a, b: wb[(a, b)])(keyx, keyz)
    amp = LUMP_TOP + (LUMP_EDGE - LUMP_TOP) * wB
    step = 2.0
    if front is not None:
        amp = amp * front
    out = np.where(f, hc + np.round(n * amp / step) * step, np.nan)
    # TAPER: one or two ledges on every inside drop, their depth wandering along the wall
    for it in range(TAPER_STEPS):
        f = np.isfinite(out)
        pad = np.pad(np.where(f, out, np.nan), 1, constant_values=np.nan)
        nbs = np.stack([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]])
        with np.errstate(all="ignore"):
            low = np.nanmin(nbs, axis=0)
        drop = out - low
        TX8 = (np.floor((X - x0) / TAPER_BLOCK) + 0.5) * TAPER_BLOCK + x0
        TZ8 = (np.floor((Z - z0) / TAPER_BLOCK) + 0.5) * TAPER_BLOCK + z0
        tn = np.round((_vnoise(TX8, TZ8, 16.0, seed + 31 + it) + 1) * 2) / 4  # 5 ledge depths, per 8-stud block
        # a fixed ledge depth per block (not a share of the drop, which differs cell by cell and stops merging)
        depth = np.minimum(TAPER_DEPTH[0] + (TAPER_DEPTH[1] - TAPER_DEPTH[0]) * tn, drop * 0.5)
        cut = np.where(f & np.isfinite(low) & (drop > TAPER_MIN) & (True if front is None else front > 0), depth, 0.0)
        out = np.where(cut > 0, np.round((out - cut) / 2.0) * 2.0, out)
    return out


def _heights(height, rgb, rim_h, foot, x0, z0, px, quant, band, hub_dir, seed=0):
    """4-stud cell heights (silhouette percentile, 1-stud steps), with every cell outside the facing band set to its
    8-stud block's height; plus mean colours, the lowest art per cell (for skirts) and the grid size."""
    cell = 4
    k = int(cell / px)
    H, W = height.shape
    ni, nj = W // k, H // k
    hb = height[:nj * k, :ni * k].reshape(nj, k, ni, k).transpose(2, 0, 3, 1).reshape(ni, nj, k * k)
    cb = rgb[:nj * k, :ni * k].reshape(nj, k, ni, k, 3).transpose(2, 0, 3, 1, 4).reshape(ni, nj, k * k, 3)
    cover = np.isfinite(hb).mean(2)
    q = quant or FINE_QUANT
    with np.errstate(all="ignore"):
        h4 = np.nanpercentile(np.where(np.isfinite(hb), hb, np.nan), SILHOUETTE, axis=2)
        # 8-stud blocks: the same percentile over the block's 64 pixels, shared by its four cells
        hb8 = height[:nj * k, :ni * k].reshape(nj // 2, 2 * k, ni // 2, 2 * k).transpose(2, 0, 3, 1).reshape(
            ni // 2, nj // 2, 4 * k * k)
        h8 = np.nanpercentile(np.where(np.isfinite(hb8), hb8, np.nan), SILHOUETTE, axis=2)
    h8 = np.repeat(np.repeat(h8, 2, 0), 2, 1)
    cxs = x0 + (np.arange(ni) + 0.5) * cell
    czs = z0 + (np.arange(nj) + 0.5) * cell
    X, Z = np.meshgrid(cxs, czs, indexing="ij")
    proj = (X - ISLAND / 2) * hub_dir[0] + (Z - ISLAND / 2) * hub_dir[1]
    ci, cj = (X // 128).astype(int), (Z // 128).astype(int)
    inside = (ci >= 0) & (ci < foot.shape[0]) & (cj >= 0) & (cj < foot.shape[1])
    inside[inside] = foot[ci[inside], cj[inside]]
    present = inside & (cover >= 0.25)
    smax = proj[present].max() if present.any() else 0.0
    facing = proj >= smax - band if band > 0 else np.zeros_like(present)
    hc = np.where(facing, h4, np.where(np.isfinite(h8), h8, h4))
    hc = np.where(present, np.round(hc / q) * q - OFF_LATTICE, np.nan)
    # holes inside the footprint (a landmark's base, a pool or a gap between props at 4 studs) would open the far
    # mesh onto the sky with no rim under them: fill them from their lowest filled neighbour, inward
    # only holes the rim does not reach: empty cells connected to the outside (coves, notches the rim follows) stay
    # open, so the far mesh still stops where the rim turns in
    empty = ~np.isfinite(hc)
    reach = empty & ~inside
    while True:
        pad = np.pad(reach, 1, constant_values=True)
        grown = empty & (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:] | reach)
        if (grown == reach).all():
            break
        reach = grown
    enclosed = inside & empty & ~reach
    for _ in range(64):
        hole = enclosed & ~np.isfinite(hc)
        if not hole.any():
            break
        pad = np.pad(hc, 1, constant_values=np.nan)
        with np.errstate(all="ignore"):
            nb = np.nanmin(np.stack([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]]), axis=0)
        grow = hole & np.isfinite(nb)
        if not grow.any():
            break
        hc = np.where(grow, nb, hc)
    # only the part of the island the hub sees (FRONT_SHARE of its depth, in 32-stud steps so blocks stay whole)
    smin = proj[present].min() if present.any() else 0.0
    cut_at = smax - FRONT_SHARE * (smax - smin)
    PB = (np.floor((X - x0) / 32) + 0.5) * 32 + x0, (np.floor((Z - z0) / 32) + 0.5) * 32 + z0
    pproj = (PB[0] - ISLAND / 2) * hub_dir[0] + (PB[1] - ISLAND / 2) * hub_dir[1]
    front = (pproj >= cut_at).astype(float)
    hc = _break_up(hc, cell, x0, z0, q, seed, front)
    hc = np.where(np.isfinite(hc), np.round((hc + OFF_LATTICE) / q) * q - OFF_LATTICE, np.nan)  # back off the lattice
    # slivers: a cell with fewer than two filled neighbours (a stray stub in a rim notch) is dropped, so every far-mesh
    # edge has the rim under it
    for _ in range(4):
        f = np.isfinite(hc)
        pad = np.pad(f, 1, constant_values=False)
        nbs = pad[:-2, 1:-1].astype(int) + pad[2:, 1:-1] + pad[1:-1, :-2] + pad[1:-1, 2:]
        stub = f & (nbs < 2)
        if not stub.any():
            break
        hc = np.where(stub, np.nan, hc)
    w = np.isfinite(hb)[..., None]
    colc = (cb * w).sum(2) / np.maximum(w.sum(2), 1)
    with np.errstate(all="ignore"):
        low = np.nanmin(np.where(np.isfinite(hb), hb, np.nan), axis=2)
        if rim_h is not None:  # the skirt also reaches 1 below the lowest rim top in the cell
            rb = rim_h[:nj * k, :ni * k].reshape(nj, k, ni, k).transpose(2, 0, 3, 1).reshape(ni, nj, k * k)
            rl = np.nanmin(np.where(np.isfinite(rb), rb, np.nan), axis=2) + 1.0
            low = np.where(np.isfinite(rl), np.fmin(low, rl), low)
    return hc, colc, low, cell, k, ni, nj


_PACK: dict = {}


def _packed(textures):
    """Textures packed once per build (the rasteriser wants one byte buffer); keyed by the list's identity."""
    k = id(textures)
    if _PACK.get("key") != k:
        textures = textures or [np.full((1, 1, 3), 255, np.uint8)]
        packed = np.ascontiguousarray(np.concatenate([np.ascontiguousarray(t, dtype=np.uint8).reshape(-1) for t in textures]))
        sizes = [t.shape[0] * t.shape[1] * 3 for t in textures]
        toff = np.ascontiguousarray(np.array([0] + list(np.cumsum(sizes)[:-1]), dtype=np.int64))
        tws = np.ascontiguousarray(np.array([t.shape[1] for t in textures], dtype=np.int32))
        ths = np.ascontiguousarray(np.array([t.shape[0] for t in textures], dtype=np.int32))
        _PACK.clear()
        _PACK.update(key=k, val=(packed, toff, tws, ths), ref=textures)
    return _PACK["val"]


def _raster_side(tris, uvs, cols, tex, textures, axis, sign, a0, y_top, A, Hy):
    """Side render looking along -sign*axis (the camera on the + side for sign +1): image over (along, height),
    along = z for axis 0, x for axis 2, from a0 at 1 px a stud; rows from y_top downward. (rgb, hit mask)."""
    lib = clib.load("raster")
    lib.raster.restype = None
    out = np.zeros((Hy, A, 3), np.float32)
    zbuf = np.full((Hy, A), np.inf, np.float32)
    if len(tris) == 0:
        return out, np.zeros((Hy, A), bool)
    along = 2 if axis == 0 else 0
    sx = tris[..., along] - a0
    sy = y_top - tris[..., 1]
    xy = np.stack([sx, sy], -1).astype(np.float32)
    z = (-sign * tris[..., axis]).astype(np.float32)  # nearer to the camera = smaller
    packed, toff, tws, ths = _packed(textures)
    a = [np.ascontiguousarray(v) for v in (xy, z, uvs.astype(np.float32), cols.astype(np.float32),
                                           tex.astype(np.int32))] + [packed, toff, tws, ths]
    lib.raster(ctypes.c_int(len(z)), *[ctypes.c_void_p(v.ctypes.data) for v in a],
               ctypes.c_void_p(out.ctypes.data), ctypes.c_void_p(zbuf.ctypes.data), ctypes.c_int(A), ctypes.c_int(Hy))
    return out, np.isfinite(zbuf)


class _Shelf:
    """Shelf packer over a list of free rectangles (x, y, w, h)."""

    def __init__(self, regions):
        self.regions = [list(r) + [0, 0, 0] for r in regions]  # x, y, w, h, shelf y, shelf x, shelf h

    def place(self, w, h):
        for r in self.regions:
            x, y, W, H, sy, sx, sh = r
            if w > W or h > H:
                continue
            if sx + w > W:  # new shelf
                sy, sx, sh = sy + sh, 0, 0
            if sy + h > H:
                continue
            r[4], r[5], r[6] = sy, sx + w, max(sh, h)
            return x + sx, y + sy
        return None


def _mesh_v4(hc, colc, cell, x0, z0, skirt, inset, low, rgb, height, px, art):
    """Top quads (greedy, as _mesh) and merged walls, with a 1024 x 1024 texture: tops at 1 stud a texel from the
    top-down render, walls each in their own atlas rectangle painted from a side render of the art behind them."""
    tris, uvs, cols, tex, textures = art
    ni, nj = hc.shape
    present = np.isfinite(hc)

    def outer(i, j, di, dj):
        ii, jj = i + di, j + dj
        return not (0 <= ii < ni and 0 <= jj < nj and present[ii, jj])
    flags = np.zeros((ni, nj), np.int64)
    for i in range(ni):
        for j in range(nj):
            if present[i, j]:
                flags[i, j] = sum(b << kk for kk, b in enumerate(
                    (outer(i, j, -1, 0), outer(i, j, 1, 0), outer(i, j, 0, -1), outer(i, j, 0, 1))))
    key = np.where(present, hc * 16 + flags, -1e12)

    def span(i, j):
        f = flags[i, j]
        xa, xb = x0 + i * cell + (inset if f & 1 else 0), x0 + (i + 1) * cell - (inset if f & 2 else 0)
        za, zb = z0 + j * cell + (inset if f & 4 else 0), z0 + (j + 1) * cell - (inset if f & 8 else 0)
        return xa, xb, za, zb

    # tops texture region: the footprint's bounding box at 1 stud a texel
    ii, jj = np.nonzero(present)
    bx0, bz0 = x0 + ii.min() * cell, z0 + jj.min() * cell
    tw = int(np.ceil((ii.max() + 1 - ii.min()) * cell))
    th = int(np.ceil((jj.max() + 1 - jj.min()) * cell))
    if tw > ATLAS or th > ATLAS:
        raise SystemExit("farlod: footprint wider than the atlas")
    img = np.zeros((ATLAS, ATLAS, 3), np.float32)
    # raster pixel (column c, row r) covers x0 + c*px .. ; the tops region starts at (bx0, bz0)
    c0, r0 = int(round((bx0 - x0) / px)), int(round((bz0 - z0) / px))
    sub = rgb[r0:r0 + th, c0:c0 + tw].copy()
    hgt = height[r0:r0 + th, c0:c0 + tw]
    fill = np.repeat(np.repeat(colc.transpose(1, 0, 2), cell, 0), cell, 1)[r0:r0 + th, c0:c0 + tw]
    empty = ~np.isfinite(hgt)
    sub[empty] = fill[empty]
    # everything outside the tops and the wall rectangles takes the island's mean colour, so the mip levels the far
    # view samples never pull black into the edges
    img[:] = sub.reshape(-1, 3).mean(0)
    img[:th, :tw] = sub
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
        ua, ub = (xa - bx0) / ATLAS, (xb - bx0) / ATLAS
        va, vb = (za - bz0) / ATLAS, (zb - bz0) / ATLAS
        quad([(xa, y, za), (xa, y, zb), (xb, y, zb), (xb, y, za)], (0, 1, 0), [(ua, va), (ua, vb), (ub, vb), (ub, va)])

    # walls: per cell edge (as _mesh), then merged along their plane where neighbours share the height range
    segs = {}  # (axis, sign, plane, lo, hi) -> [(a, b, i, j)]
    for i in range(ni):
        for j in range(nj):
            if not present[i, j]:
                continue
            y = float(hc[i, j])
            xa, xb, za, zb = span(i, j)
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if outer(i, j, di, dj):
                    lo = y - skirt
                    if low is not None and skirt > 0 and np.isfinite(low[i, j]):
                        lo = min(lo, float(low[i, j]) - 2.0)
                else:
                    lo = float(hc[i + di, j + dj])
                if lo >= y - 0.01:
                    continue
                if di:
                    k_ = (0, di, round(xb if di > 0 else xa, 4), round(lo, 4), round(y, 4))
                    segs.setdefault(k_, []).append((za, zb))
                else:
                    k_ = (2, dj, round(zb if dj > 0 else za, 4), round(lo, 4), round(y, 4))
                    segs.setdefault(k_, []).append((xa, xb))
    walls = []
    for (axis, sg, plane, lo, hi), runs in segs.items():
        runs.sort()
        cur = None
        for a, b in runs:
            if cur and abs(cur[1] - a) < 1e-4:
                cur[1] = b
            else:
                if cur:
                    walls.append((axis, sg, plane, lo, hi, cur[0], cur[1]))
                cur = [a, b]
        walls.append((axis, sg, plane, lo, hi, cur[0], cur[1]))

    # atlas rectangles: try 1 stud a texel, coarser until every wall fits beside and under the tops
    regions = [(tw + 2, 0, ATLAS - tw - 2, th + 2), (0, th + 2, ATLAS, ATLAS - th - 2)]
    order = sorted(range(len(walls)), key=lambda n: -(walls[n][4] - walls[n][3]))
    for ws in (1.0, 1.5, 2.0, 3.0, 4.0):
        sh = _Shelf(regions)
        rects = {}
        ok = True
        for n in order:
            axis, sg, plane, lo, hi, a, b = walls[n]
            w = int(np.ceil((b - a) / ws)) + 2
            h = int(np.ceil((hi - lo) / ws)) + 2
            at = sh.place(w, h)
            if at is None:
                ok = False
                break
            rects[n] = (at[0], at[1], w, h)
        if ok:
            break
    else:
        raise SystemExit("farlod: walls do not fit the atlas")

    # paint each wall from a side render of the art within WALL_WINDOW behind its plane
    ally = tris[..., 1]
    y_top = float(np.ceil(np.nanmax(ally))) + 2
    Hy = int(np.ceil(y_top - np.floor(np.nanmin(ally)))) + 4
    A = int(round((ISLAND + 2 * MARGIN) / px)) + 2
    nrm = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    nl = np.linalg.norm(nrm, axis=1) + 1e-12
    cen = tris.mean(1)
    by_plane = {}
    for n, wdef in enumerate(walls):
        by_plane.setdefault(wdef[:3], []).append(n)
    for (axis, sg, plane), ns in by_plane.items():
        facing = (nrm[:, axis] * sg / nl) > 0.5
        behind = (cen[:, axis] - plane) * sg
        m = facing & (behind <= 1.5) & (behind >= -WALL_WINDOW)
        a0 = (z0 if axis == 0 else x0) - 1
        side, hit = _raster_side(tris[m], uvs[m], cols[m], tex[m], textures, axis, sg, a0, y_top, A, Hy)
        for n in ns:
            _, _, _, lo, hi, a, b = walls[n]
            rx, ry, w, h = rects[n]
            us = a + (np.arange(w) - 0.5) * ws  # texel centres, one texel of border either side
            ys = hi - (np.arange(h) - 0.5) * ws
            ci = np.clip(np.floor(us - a0).astype(int), 0, A - 1)
            # WAVE: each column of the wall samples the side render shifted up or down by noise along the wall
            wseed = int(abs(plane) * 7 + axis * 13 + (sg > 0)) & 0xFFFF
            dy = _vnoise(us, np.full_like(us, plane), WAVE_SCALE, wseed) * WAVE_AMP
            RI = np.clip(np.floor(y_top - ys[:, None] - dy[None, :]).astype(int), 0, Hy - 1)
            CI = np.broadcast_to(ci[None, :], RI.shape)
            block = side[RI, CI] * (1 + WAVE_SHADE * _vnoise(us[None, :], ys[:, None], 6.0, wseed + 3))[..., None]
            got = hit[RI, CI]
            # where nothing stands behind the plane: the shaded top colour of the cell above the wall
            cells_i = np.clip(np.floor(((us if axis == 2 else np.full_like(us, plane - sg * 1.0)) - x0) / cell).astype(int), 0, ni - 1)
            cells_j = np.clip(np.floor(((us if axis == 0 else np.full_like(us, plane - sg * 1.0)) - z0) / cell).astype(int), 0, nj - 1)
            fb = colc[cells_i, cells_j] * 0.72
            block = np.where(got[..., None], block, fb[None, :, :])
            img[ry:ry + h, rx:rx + w] = block
            ua, ub = (rx + 1) / ATLAS, (rx + 1 + (b - a) / ws) / ATLAS
            vt, vb = (ry + 1) / ATLAS, (ry + 1 + (hi - lo) / ws) / ATLAS
            if axis == 0:
                v = [(plane, lo, a), (plane, hi, a), (plane, hi, b), (plane, lo, b)]
                if sg < 0:
                    v = [(plane, lo, b), (plane, hi, b), (plane, hi, a), (plane, lo, a)]
                    uv = [(ub, vb), (ub, vt), (ua, vt), (ua, vb)]
                else:
                    uv = [(ua, vb), (ua, vt), (ub, vt), (ub, vb)]
                quad(v, (float(sg), 0.0, 0.0), uv)
            else:
                v = [(b, lo, plane), (b, hi, plane), (a, hi, plane), (a, lo, plane)]
                uv = [(ub, vb), (ub, vt), (ua, vt), (ua, vb)]
                if sg < 0:
                    v = [(a, lo, plane), (a, hi, plane), (b, hi, plane), (b, lo, plane)]
                    uv = [(ua, vb), (ua, vt), (ub, vt), (ub, vb)]
                quad(v, (0.0, 0.0, float(sg)), uv)
    return (np.array(P, np.float32), np.array(N, np.float32), np.array(UV, np.float32), np.array(I, np.uint32),
            (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))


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
    hub_dir = _hub_direction(island)
    best = None
    for band in FACING_BANDS:
        hc, colc, low, cell, k, ni, nj = _heights(height, rgb, rim_h, foot, x0, z0, px, quant, band, hub_dir,
                                                   seed=sum(map(ord, island)))
        P, N, UV, I, img = _mesh_v4(hc, colc, cell, x0, z0, skirt, inset, low, rgb, height, px,
                                    (tris, uvs, cols, tex, textures))
        best = (P, N, UV, I, img, band)
        if len(I) // 3 <= target_tris:
            break
    P, N, UV, I, img, band = best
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
        "atlas": {"width": img.shape[1], "height": img.shape[0], "texelsPerVoxel": 0, "cellStuds": cell,
                  "facingBand": band},
        "parts": [{"name": name, "material": "SmoothPlastic", "textured": True, "tris": ntri, "transparency": 0,
                   "role": None, "size": [round(float(v), 4) for v in (hi - lo)],
                   "centre": [round(float(v), 4) for v in (lo + hi) / 2], "colour": None}],
        "collision": [], "collisionMode": "none", "collisionLimit": 0,
        "spec": {"cellStuds": cell, "facingBand": band, "pxStuds": px, "heightStep": FINE_QUANT,
                 "silhouette": SILHOUETTE, "texStuds": 1, "skirt": skirt, "inset": inset,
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
