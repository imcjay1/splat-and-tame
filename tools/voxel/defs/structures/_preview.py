#!/usr/bin/env python3
"""Review renders for the structures defs: single assets from several angles, and composition scenes.

  python3 _preview.py view G_GateArch_Meadow [--az 20 --el 25 --size 900 --pal meadow] [--out /tmp/x.png]
  python3 _preview.py scene bridge|fence|plaza|hub [--pal meadow] [--out ...]
A scene places several assets (anchors snapped to the studs grid, yaw in 90 degree steps) and renders them with the
kit's own software renderer, so seams between modular pieces are visible.
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
from voxkit import kit, mesher, palette as palmod, render  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402
from voxkit.mesher import MeshResult, Part  # noqa: E402

sys.path.insert(0, HERE)
from _build import discover  # noqa: E402

_CACHE = {}


def find(asset):
    for d in discover():
        for a, params in kit.expand(d):
            if a == asset:
                return d, a, params
    raise SystemExit(f"no asset {asset}")


def build_mem(asset, pal="meadow"):
    key = (asset, pal)
    if key in _CACHE:
        return _CACHE[key]
    d, a, params = find(asset)
    mod = kit.load_def(d)
    meta = dict(mod.META)
    meta.update(params.get("meta", {}))
    voxel = params.get("voxel", meta.get("voxel")) or kit.CONFIG["voxelSize"]
    tile = kit.CONFIG["tileVoxels"]
    W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
    seed = kit._seed(a) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    ctx = kit.Ctx(a, params, voxel, tile, np.random.default_rng(seed), seed)
    mod.build(g, ctx)
    p = palmod.load(pal)
    res = mesher.mesh(g, p.materials, voxel, closed=tuple(meta.get("closed", ())), k=kit.CONFIG.get("texelsPerVoxel", 4), name=a)
    atlas = mesher.bake(g, res, p, ao=True)
    _CACHE[key] = (res, atlas, p, meta, voxel)
    return _CACHE[key]


def view(asset, pal="meadow", az=35, el=30, size=900, label=None, figure=True):
    res, atlas, p, meta, voxel = build_mem(asset, pal)
    return render.render(res, p, atlas, size=size, az=az, el=el, figure=figure,
                         label=label or f"{asset} [{pal}] {res.tris} tris")


def _rot(a, yaw):
    c, s = round(math.cos(math.radians(yaw))), round(math.sin(math.radians(yaw)))
    R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], float)
    return a @ R.T


def scene_image(items, pal="meadow", az=35, el=30, size=1100, label=None, figure=True, ground=None):
    """items: (asset, (x, y, z) studs, yaw). Merges atlases vertically so one render call draws everything."""
    built = [(build_mem(a, pal), off, yaw) for a, off, yaw in items]
    maxw = max(b[0][1].shape[1] if b[0][1] is not None else 1 for b in built)
    total_h = sum(b[0][1].shape[0] if b[0][1] is not None else 0 for b in built)
    atl = np.zeros((total_h, maxw, 3), np.uint8)
    parts, y0, lo, hi = [], 0, np.full(3, 1e9), np.full(3, -1e9)
    for (res, atlas, p, meta, voxel), off, yaw in built:
        AH, AW = atlas.shape[:2] if atlas is not None else (0, 1)
        if atlas is not None:
            atl[y0:y0 + AH, :AW] = atlas
        for pt in res.parts:
            q = Part(pt.name, pt.material, pt.textured, pt.role, pt.quads, pt.transparency)
            q.positions = (_rot(pt.positions.astype(float), yaw) + np.asarray(off, float)).astype(np.float32)
            q.normals = _rot(pt.normals.astype(float), yaw).astype(np.float32)
            if pt.textured:
                uv = pt.uvs.copy()
                uv[:, 0] = uv[:, 0] * AW / maxw
                uv[:, 1] = (uv[:, 1] * AH + y0) / total_h
                q.uvs = uv
            else:
                q.uvs = pt.uvs
            q.indices = pt.indices
            parts.append(q)
            lo = np.minimum(lo, q.positions.min(0))
            hi = np.maximum(hi, q.positions.max(0))
        y0 += AH
    mr = MeshResult(parts, 4, (maxw, total_h), 0.5, (1, 1, 1), lo, hi)
    pal_o = palmod.load(pal)
    return render.render(mr, pal_o, atl, size=size, az=az, el=el, figure=figure, label=label)


def scene(name, pal):
    S = []
    if name == "bridge":
        for kind, z0 in (("A", 0), ("B", 12), ("C", 24)):
            S.append((f"B_Bridge_End_{kind}", (0, 0, z0), 0))
            for i in range(4):
                S.append((f"B_Bridge_16_{kind}", (16 + 16 * i, 0, z0), 0))
            S.append((f"B_Bridge_End_{kind}", (16 * 5, 0, z0), 180))
    elif name.startswith("bridge") and len(name) == 7:
        kind = name[-1]
        S.append((f"B_Bridge_End_{kind}", (0, 0, 0), 0))
        for i in range(3):
            S.append((f"B_Bridge_16_{kind}", (16 + 16 * i, 0, 0), 0))
        S.append((f"B_Bridge_End_{kind}", (16 * 4, 0, 0), 180))
    elif name == "pier":
        S.append(("O_PierStart_A", (0, 0, 0), 0))
        for i in range(3):
            S.append(("O_Pier_8_A", (8 * (i + 1), 0, 0), 0))
        S.append(("O_PierEnd_A", (32, 0, 0), 0))
        S.append(("O_PierStart_B", (0, 0, 10), 0))
        for i in range(3):
            S.append(("O_Pier_8_B", (8 * (i + 1), 0, 10), 0))
        S.append(("O_PierEnd_B", (32, 0, 10), 0))
    elif name == "railing":
        yaw = {(1, 0): 0, (0, 1): 270, (-1, 0): 180, (0, -1): 90}
        for z0, st in ((0, "A"), (14, "B")):
            for i in range(3):
                S.append((f"O_Railing_8_{st}", (8 * i, 0, z0), 0))
            S.append((f"O_RailingCorner_{st}", (24, 0, z0), 0))
            S.append((f"O_RailingPost_{st}", (32, 0, z0), 0))
    elif name == "fence":
        yaw = {(1, 0): 0, (0, 1): 270, (-1, 0): 180, (0, -1): 90}
        P, sides = (0, 0), [((1, 0), "A"), ((0, 1), "B"), ((-1, 0), "A"), ((0, -1), "B")]
        for si, (d, st) in enumerate(sides):
            for i in range(3):
                nm = f"F_Fence_8_{st}"
                if si == 0 and i == 1:
                    nm = f"F_FenceGate_{st}"
                S.append((nm, (P[0] + d[0] * (3 + 8 * i), 0, P[1] + d[1] * (3 + 8 * i)), yaw[d]))
            P = (P[0] + d[0] * 24, P[1] + d[1] * 24)
        # open run closed by a finial post, and a corner piece
        for i in range(3):
            S.append(("F_Fence_8_B", (43 + 8 * i, 0, 0), 0))
        S.append(("F_FencePost_B", (67, 0, 0), 0))
        S.append(("F_FenceCorner_A", (47 - 0 + 40 - 40 + 8, 0, 20), 0))
    return scene_image(S, pal, label=f"scene {name} [{pal}]")


def row(names, pal="meadow", az=35, el=30, size=1100, gap=3, yaw=0):
    items, x = [], 0.0
    for n in names:
        res, atlas, p, meta, voxel = build_mem(n, pal)
        W, H, D = res.grid_shape
        w = max(W, D) * voxel if yaw % 180 else W * voxel
        items.append((n, (x + w / 2, 0, 0), yaw))
        x += w + gap
    shift = x / 2
    items = [(n, (o[0] - shift, o[1], o[2]), yw) for n, o, yw in items]
    return scene_image(items, pal, az=az, el=el, size=size, label=" ".join(names) + f" [{pal}]")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("mode")
    ap.add_argument("name", nargs="+")
    ap.add_argument("--az", type=float, default=35)
    ap.add_argument("--el", type=float, default=30)
    ap.add_argument("--size", type=int, default=900)
    ap.add_argument("--pal", default="meadow")
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    if a.mode == "view":
        im = view(a.name[0], a.pal, a.az, a.el, a.size)
    elif a.mode == "row":
        im = row(a.name, a.pal, a.az, a.el, a.size)
    else:
        im = scene(a.name[0], a.pal)
    out = a.out or f"/tmp/{a.name[0]}_{a.pal}_{int(a.az)}.png"
    im.save(out)
    print(out)
