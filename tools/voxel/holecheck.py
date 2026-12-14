#!/usr/bin/env python3
"""Map hole detector: renders the composed islands and the hub from many viewpoints and flags what a player would read
as a hole in the world.

Two kinds, found with an id-and-depth buffer of the structural pieces only (terrain, rims, walls, cliffs, massif,
underside; props, trees and water are left out, so a gap is never "filled" by a bush):

- backface: the nearest surface along a view ray is the back of a face. Roblox culls back faces, so that pixel shows
  whatever lies behind: a piece's open side (a `closed` tile side or a cut end) exposed to the camera, or a ray that
  slipped between two pieces into the inside of a third. Reported with the piece whose back face it is.
- slit: a narrow band (at most --slit-max studs wide) that is more than --slit-depth studs deeper than the surface on
  both sides of it, while the two sides are the same surface (similar depth): a crack between two cliff pieces, a slot
  between wall courses, the sky through a seam.

Flagged pixels are turned into island-local points and merged into clusters on a 4-stud grid across every view; a
cluster seen in fewer than --min-views views or with fewer than --min-pix pixels in its best view is noise (T-junction
sparkles). Each cluster lists the pieces around it (KitId@stage).

  python3 tools/voxel/holecheck.py                    # all 4 islands and the hub; exit 1 if any hole is found
  python3 tools/voxel/holecheck.py Meadow Hub --json /tmp/holes.json --shots /tmp/holes   # + one image per hole
  python3 tools/voxel/holecheck.py Candy --fast       # fewer viewpoints (about 4x quicker)

Viewpoints: rings round the island at several heights, close views of every outer edge every 64 studs (above, level
and below the rim), up from under the island, and a player's eye on every stage cell looking round 8 ways.
Needs built meshes (build.py) and gcc (voxkit/csrc/idbuf.c); scipy for the component labelling.
"""
from __future__ import annotations

import argparse
import ctypes
import json
import math
import os
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402

from voxkit import clib, glb, kit, scene  # noqa: E402

ISLANDS = ("Meadow", "Candy", "Crystal", "Storm", "Hub")
STRUCT_CLASS = {"ground", "border", "path", "massif", "massif_chip"}
STRUCT_ROLE = {"bluff", "underside", "massif", "islet", "stairs"}
SKIP_KIT = ("T_Waterfall_", "K_")          # falls and clouds are see-through art, not walls
GRID = 4.0                                 # cluster cell, studs
BOXES: list = []                           # per piece (R, p, local min, local max), filled by gather()
SKY = 1.0e5


# ---- scene ---------------------------------------------------------------------------------------------------------

def structural(pc: dict) -> bool:
    k = pc["kit"]
    if k.startswith(SKIP_KIT):
        return False
    if pc.get("class") in ("S", "M", "L", "XL") and not k.startswith("T_"):
        return False  # props, even the massif's trees (role "massif")
    if pc.get("role") in STRUCT_ROLE or pc.get("class") in STRUCT_CLASS:
        return True
    return k.startswith("T_") and pc.get("class") not in ("S", "M", "L", "XL")


def items_for(island: str):
    """[(layout-like, origin)] in island coordinates (the hub: world coordinates round its centre)."""
    if island == "Hub":
        from compose.islands import hub
        data = json.load(open(os.path.join(kit.REPO, "assets", "world", "layouts", "Hub", "hub.json")))
        return hub.hub_items(data), None
    from compose.cli import load_island
    from compose.render import island_items
    mod, spec = load_island(island)
    return island_items(spec, landmark=False), spec


def gather(items, structural_only=True):
    """Triangles (n,3,3), normals (n,3), piece id per triangle, the piece table [(stage, kit, p)] and the piece boxes
    [(R, p, local min, local max)]."""
    index = scene.piece_index()
    T, N, P, table = [], [], [], []
    global BOXES
    BOXES = []
    for L, o in items:
        for pc in L["pieces"]:
            if structural_only and not structural(pc):
                continue
            meta = index.get(pc["kit"])
            if not meta or not meta["files"].get("glb"):
                continue
            path = os.path.join(kit.REPO, meta["files"]["glb"])
            g = scene._glb_cache.get(path) or glb.read(path)
            scene._glb_cache[path] = g
            R = scene._rot(pc.get("yaw", 0))
            p = np.array(pc["p"], float) + o      # p already carries any zfight nudge
            pid = len(table)
            table.append((L["stageId"], pc["kit"], [round(float(v), 2) for v in p]))
            pos = np.concatenate([mm["positions"] for mm in g["meshes"]])
            BOXES.append((R, p, pos.min(0), pos.max(0)))
            for mm in g["meshes"]:
                if mm["name"].endswith("_Water"):
                    continue
                tri = mm["indices"].reshape(-1, 3)
                T.append(mm["positions"][tri] @ R.T + p)
                N.append(mm["normals"][tri[:, 0]] @ R.T)
                P.append(np.full(len(tri), pid, np.int32))
    return np.concatenate(T), np.concatenate(N), np.concatenate(P), table


# ---- views ---------------------------------------------------------------------------------------------------------

def island_frame(island, spec, tris):
    """(cells {(c, r): floor}, outline edges [(point, outward, floor)], centre, radius)."""
    lo, hi = tris.reshape(-1, 3).min(0), tris.reshape(-1, 3).max(0)
    ctr = (lo + hi) / 2
    cells, edges = {}, []
    if spec is not None:
        from compose.spec import CELL, EDGES
        for c in [(i, j) for i in range(5) for j in range(5)]:
            if spec.cell_kind(c) != "outer":
                cells[c] = spec.cell_floor(c)
        for (i, j), f in cells.items():
            for e, (dx, dz) in EDGES.items():
                if (i + dx, j + dz) in cells:
                    continue
                for s in range(16, 128, 32):
                    if dx:
                        pt = (i * CELL + (CELL if dx > 0 else 0), (j * CELL) + s)
                    else:
                        pt = (i * CELL + s, j * CELL + (CELL if dz > 0 else 0))
                    edges.append((np.array([pt[0], 0, pt[1]], float), np.array([dx, 0, dz], float), f))
    else:  # hub: sample its outline from the bounds of its ground
        r = max(hi[0] - lo[0], hi[2] - lo[2]) / 2
        for a in range(0, 360, 10):
            v = np.array([math.cos(math.radians(a)), 0, math.sin(math.radians(a))])
            edges.append((ctr * [1, 0, 1] + v * r * 0.92, v, 0.0))
        for x in range(int(lo[0]) + 24, int(hi[0]) - 23, 48):
            for z in range(int(lo[2]) + 24, int(hi[2]) - 23, 48):
                cells[(x, z)] = 0.0
    radius = float(np.linalg.norm((hi - lo)[[0, 2]]) / 2)
    return cells, edges, ctr, radius, lo, hi


def ground_at(tris, nrm, x, z, floor, reach=40.0):
    """Top of the walkable surface under (x, z): the highest upward face over the point that is no more than `reach`
    above the cell's floor (overhangs higher than that are a roof, not the ground)."""
    up = nrm[:, 1] > 0.5
    t = tris[up]
    mn, mx = t.min(1), t.max(1)
    inside = (mn[:, 0] <= x) & (mx[:, 0] >= x) & (mn[:, 2] <= z) & (mx[:, 2] >= z) & (mx[:, 1] <= floor + reach)
    return float(mx[inside, 1].max()) if inside.any() else floor


def viewpoints(island, spec, cells, edges, ctr, radius, lo, hi, fast=False, tris=None, nrm=None):
    """[(name, eye, target, fov)]"""
    V = []
    top, bot = float(hi[1]), float(lo[1])
    step = 30 if fast else 15
    for h in ((top + 40, (top + bot) / 2, bot - 60) if not fast else (top + 30, bot - 40)):
        for a in range(0, 360, step):
            v = np.array([math.cos(math.radians(a)), 0, math.sin(math.radians(a))])
            V.append((f"ring{int(h)}@{a}", ctr * [1, 0, 1] + v * (radius + 160) + [0, h, 0],
                      ctr * [1, 0, 1] + [0, (top + bot) / 2, 0], 55.0))
    every = 2 if fast else 1
    for n, (pt, out, f) in enumerate(edges):
        if n % every:
            continue
        for dy, dist, aim in ((24, 50, -20), (-20, 45, -30), (-70, 60, -50)):
            for turn in ((0,) if fast else (-35, 0, 35)):
                c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
                d = np.array([out[0] * c - out[2] * s, 0, out[0] * s + out[2] * c])
                eye = pt + d * dist + [0, f + dy, 0]
                V.append((f"edge{n}{'' if not turn else ('L' if turn < 0 else 'R')}{dy}", eye,
                          pt + [0, f + aim, 0], 70.0))
    for gx in (0.25, 0.5, 0.75):
        for gz in (0.25, 0.5, 0.75):
            p = lo + (hi - lo) * [gx, 0, gz]
            V.append((f"below{gx}{gz}", np.array([p[0] + 30, bot - 90, p[2] + 30]), np.array([p[0], bot + 40, p[2]]), 70.0))
    from compose.spec import CELL
    for (i, j), f in cells.items():
        if spec is not None:
            pts = [(i * CELL + a, j * CELL + b) for a in ((40, 88) if not fast else (64,)) for b in ((40, 88) if not fast else (64,))]
        else:
            pts = [(i, j)]
        for x, z in pts:
            g = ground_at(tris, nrm, x, z, f, 60.0) if tris is not None else f
            eye = np.array([x, g + 7, z], float)
            for a in range(0, 360, 45 if not fast else 90):
                v = np.array([math.cos(math.radians(a)), 0, math.sin(math.radians(a))])
                for pitch in (4,):
                    V.append((f"eye{i},{j}@{a}/{pitch}", eye, eye + v * 60 + [0, 60 * math.tan(math.radians(pitch)), 0], 75.0))
    return V


# ---- per view --------------------------------------------------------------------------------------------------------

def camera(eye, target, W, H, fov):
    f = target - eye
    f = f / np.linalg.norm(f)
    right = np.cross(f, [0, 1, 0])
    if np.linalg.norm(right) < 1e-6:
        right = np.array([1.0, 0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, f)
    foc = (W / 2) / math.tan(math.radians(fov / 2))
    return f, right, up, foc


def clip_near(rel, depth, near):
    """Clip triangles (eye-relative, with view depths) to depth >= near: (triangles, source index per triangle)."""
    out, src = [], []
    for i, (t, d) in enumerate(zip(rel, depth)):
        poly = []
        for k in range(3):
            a, b = t[k], t[(k + 1) % 3]
            da, db = d[k] - near, d[(k + 1) % 3] - near
            if da >= 0:
                poly.append(a)
            if (da >= 0) != (db >= 0):
                poly.append(a + (b - a) * (da / (da - db)))
        for k in range(1, len(poly) - 1):
            out.append([poly[0], poly[k], poly[k + 1]])
            src.append(i)
    if not out:
        return np.zeros((0, 3, 3)), np.zeros(0, int)
    return np.array(out), np.array(src, int)


def raster_ids(tris, eye, f, right, up, foc, W, H, near=0.5, far=700.0, front=None):
    lib = clib.load("idbuf")
    if lib is None:
        raise SystemExit("holecheck needs gcc (voxkit/csrc/idbuf.c)")
    rel = tris - eye
    depth = rel @ f
    keep = (depth > near).all(1) & (depth.min(1) < far)
    if front is not None:  # only the faces Roblox draws (front faces toward the eye)
        keep &= front
        rel_ok = front
    else:
        rel_ok = np.ones(len(tris), bool)
    sel = np.nonzero(keep)[0]
    # triangles crossing the near plane are clipped, not dropped (a dropped floor tile under the eye shows its
    # underside: a false hole)
    cut = np.nonzero(~keep & rel_ok & (depth > near).any(1) & (depth.min(1) < far))[0]
    if len(cut):
        ct, cs = clip_near(rel[cut], depth[cut], near)
        rel = np.concatenate([rel[sel], ct])
        depth = rel @ f
        sel = np.concatenate([sel, cut[cs]])
    else:
        rel, depth = rel[sel], depth[sel]
    sx = W / 2 + foc * (rel @ right) / depth
    sy = H / 2 - foc * (rel @ up) / depth
    on = ~(((sx < 0).all(1)) | ((sx > W).all(1)) | ((sy < 0).all(1)) | ((sy > H).all(1)))
    sel, sx, sy, depth = sel[on], sx[on], sy[on], depth[on]
    xy = np.ascontiguousarray(np.stack([sx, sy], -1), dtype=np.float32)
    iz = np.ascontiguousarray(1.0 / depth, dtype=np.float32)
    out = np.full((H, W), -1, np.int32)
    izb = np.zeros((H, W), np.float32)
    lib.idbuf.restype = None
    lib.idbuf(ctypes.c_int(len(sel)), ctypes.c_void_p(xy.ctypes.data), ctypes.c_void_p(iz.ctypes.data),
              ctypes.c_void_p(out.ctypes.data), ctypes.c_void_p(izb.ctypes.data), ctypes.c_int(W), ctypes.c_int(H))
    tid = np.where(out >= 0, sel[np.clip(out, 0, None)], -1)
    D = np.where(izb > 0, 1.0 / np.maximum(izb, 1e-9), SKY)
    return tid, D


def rays(W, H, f, right, up, foc):
    xs = (np.arange(W) + 0.5 - W / 2) / foc
    ys = -(np.arange(H) + 0.5 - H / 2) / foc
    return f[None, None] + xs[None, :, None] * right[None, None] + ys[:, None, None] * up[None, None]


def slits(D, P, foc, max_w, min_depth, K=24):
    """Mask of pixels in a narrow deep band (horizontal or vertical) between two pieces, plus the depth of the flanking
    surface. D: depth per pixel (SKY for none); P: piece id per pixel (-1 for sky). A band counts when it shows the sky,
    or a piece that is neither flank's piece (a recess inside one piece, such as a cave in a cliff, is drawn on purpose)."""
    from scipy import ndimage
    H, W = D.shape
    hit = np.zeros((H, W), bool)
    flank = np.full((H, W), SKY)
    for axis in (1, 0):
        lo = ndimage.minimum_filter1d(D, 2 * K + 1, axis=axis, mode="constant", cval=SKY)
        ys, xs = np.nonzero(D - lo > min_depth)
        if not len(ys):
            continue
        d = D[ys, xs]
        q = P[ys, xs]
        n = len(ys)
        bl, br = np.full(n, SKY), np.full(n, SKY)
        pl, pr = np.full(n, -2), np.full(n, -2)
        kl, kr = np.zeros(n, int), np.zeros(n, int)
        lim = W if axis == 1 else H
        for k in range(1, K + 1):
            for sgn, best, pp, kk in ((-1, bl, pl, kl), (1, br, pr, kr)):
                if axis == 1:
                    yy, xx = ys, xs + sgn * k
                    inb = (xx >= 0) & (xx < lim)
                else:
                    yy, xx = ys + sgn * k, xs
                    inb = (yy >= 0) & (yy < lim)
                v = np.full(n, SKY)
                v[inb] = D[yy[inb], xx[inb]]
                new = (kk == 0) & (v < d - min_depth)
                best[new] = v[new]
                kk[new] = k
                pv = np.full(n, -1)
                pv[inb] = P[yy[inb], xx[inb]]
                pp[new] = pv[new]
        ok = (kl > 0) & (kr > 0)
        near = np.minimum(bl, br)
        same = np.abs(bl - br) < np.maximum(2.0, 0.12 * near)
        width = (kl + kr - 1) * near / foc
        # two different pieces either side (a notch in one piece's own outline is drawn on purpose), and behind the
        # band the sky or a third piece
        other = (pl != pr) & ((d >= SKY) | ((q != pl) & (q != pr)))
        m = ok & same & other & (width <= max_w) & (width >= 0.3)
        hit[ys[m], xs[m]] = True
        flank[ys[m], xs[m]] = np.minimum(flank[ys[m], xs[m]], near[m])
    return hit, flank


def masks(tris, nrm, pid, eye, target, fov, W, H, a):
    """(focal length, rays, triangle id, displayed depth, hole mask, slit mask, slit flank depth); None when the eye
    is inside a piece (back faces along the border or over a quarter of the view: the view says nothing).

    Two buffers: every face (the true nearest surface) and front faces only (what Roblox draws, back faces culled).
    A back face nearest is a missing face; it is a hole only where the surface Roblox draws instead lies more than
    a.back_gap studs further on (sky, the far side of the island, the inside of the rock), not where another piece's
    face sits just behind it (a tile's open side against the terrace face it rests on)."""
    f, right, up, foc = camera(eye, target, W, H, fov)
    tid, D = raster_ids(tris, eye, f, right, up, foc, W, H)
    dirs = rays(W, H, f, right, up, foc)
    hitn = np.where(tid[..., None] >= 0, nrm[np.clip(tid, 0, None)], 0)
    back = (tid >= 0) & ((hitn * dirs).sum(-1) > 1e-4)
    facing = ((tris.mean(1) - eye) * nrm).sum(1) < 0
    tidf, Df = raster_ids(tris, eye, f, right, up, foc, W, H, front=facing)
    hole = back & (Df - D > a.back_gap)
    if hole.any():
        border = np.concatenate([hole[0], hole[-1], hole[:, 0], hole[:, -1]]).mean()
        if border > 0.02 or hole.mean() > 0.25:
            return None
    P = np.where(tidf >= 0, pid[np.clip(tidf, 0, None)], -1)
    m, flank = slits(Df, P, foc, a.slit_max, a.slit_depth)
    return foc, dirs, tid, Df, hole, m, flank, D


def entry_sides(pids, eye, dirs) -> dict:
    """{(piece, side, 16-stud stretch): pixels}: where each hole ray went into the piece whose back face it hit
    (side "+x", "-x", "+z", "-z", "+y", "-y" in the piece's own axes; stretch counted from the low end along the
    side). The face it went through is missing: compose/seal.py skirts tile sides found this way."""
    out: dict = {}
    for q in np.unique(pids):
        R, p, lo, hi = BOXES[q]
        m = pids == q
        o = R.T @ (eye - p)
        d = dirs[m] @ R                      # rows: R^T d
        with np.errstate(divide="ignore", invalid="ignore"):
            t1 = (lo[None] - o[None]) / d
            t2 = (hi[None] - o[None]) / d
        tn = np.where(np.isnan(np.minimum(t1, t2)), -np.inf, np.minimum(t1, t2))
        ax = np.argmax(tn, 1)
        t = tn[np.arange(len(ax)), ax]
        e = o[None] + d * t[:, None]
        for a, sgn_d, ev in zip(ax, d[np.arange(len(ax)), ax], e):
            side = ("+" if sgn_d < 0 else "-") + "xyz"[a]
            al = 2 if a == 0 else 0
            k = int(np.floor((ev[al] - lo[al]) / 16.0))
            key = (int(q), side, k)
            out[key] = out.get(key, 0) + 1
    return out


def analyse_view(tris, nrm, pid, eye, target, fov, W, H, a):
    from scipy import ndimage
    r = masks(tris, nrm, pid, eye, target, fov, W, H, a)
    if r is None:
        return None
    foc, dirs, tid, Df, back, m, flank, D = r
    found = []
    if back.any():
        lab, n = ndimage.label(back)
        for k in range(1, n + 1):
            ys, xs = np.nonzero(lab == k)
            if len(ys) < a.min_pix:
                continue
            d = D[ys, xs]
            area = len(ys) * float(np.median(np.minimum(d, 1000.0)) / foc) ** 2
            if area < a.min_area:
                continue
            pts = eye + dirs[ys, xs] * d[:, None]
            pieces = np.unique(pid[tid[ys, xs]])
            # the faces round the hole: front faces bordering the component
            ring = ndimage.binary_dilation(lab == k, iterations=2) & ~back & (tid >= 0)
            around = np.unique(pid[tid[ring]]) if ring.any() else np.array([], int)
            found.append(("backface", pts, len(ys), area, pieces.tolist(), around.tolist(), (xs.mean(), ys.mean())))
            found.append(("entry", entry_sides(pid[tid[ys, xs]], eye, dirs[ys, xs]), len(ys), area, [], [], None))
    if m.any():
        lab, n = ndimage.label(m)
        for k in range(1, n + 1):
            ys, xs = np.nonzero(lab == k)
            if len(ys) < a.min_pix:
                continue
            fd = flank[ys, xs]
            area = len(ys) * float(np.median(fd) / foc) ** 2
            if area < a.min_area:
                continue
            pts = eye + dirs[ys, xs] * fd[:, None]
            ring = ndimage.binary_dilation(lab == k, iterations=3) & ~m & (tid >= 0)
            around = np.unique(pid[tid[ring]]) if ring.any() else np.array([], int)
            sky = float((Df[ys, xs] >= SKY).mean())
            found.append(("slit" if sky < 0.5 else "slit-sky", pts, len(ys), area, [], around.tolist(),
                          (xs.mean(), ys.mean())))
    return found


# ---- clusters --------------------------------------------------------------------------------------------------------

class Clusters:
    def __init__(self):
        self.cells: dict = {}      # grid cell -> record

    def add(self, view, kind, pts, npix, area, pieces, around, centre):
        keys = {tuple(c) for c in np.floor(pts / GRID).astype(int)}
        for c in keys:
            r = self.cells.setdefault(c, {"views": {}, "kinds": set(), "pieces": set(), "around": set()})
            r["views"][view[0]] = max(r["views"].get(view[0], 0), npix)
            r["area"] = max(r.get("area", 0.0), area)
            r["kinds"].add(kind)
            r["pieces"].update(pieces)
            r["around"].update(around)
            r.setdefault("shots", []).append((npix, view, centre))

    def merge(self):
        parent = {c: c for c in self.cells}

        def find(c):
            while parent[c] != c:
                parent[c] = parent[parent[c]]
                c = parent[c]
            return c
        for c in self.cells:
            for d in [(dx, dy, dz) for dx in (-1, 0, 1) for dy in (-1, 0, 1) for dz in (-1, 0, 1)]:
                n = (c[0] + d[0], c[1] + d[1], c[2] + d[2])
                if n in self.cells:
                    a, b = find(c), find(n)
                    if a != b:
                        parent[a] = b
        groups: dict = {}
        for c in self.cells:
            groups.setdefault(find(c), []).append(c)
        out = []
        for cs in groups.values():
            views, kinds, pieces, around, shots, area = {}, set(), set(), set(), [], 0.0
            for c in cs:
                r = self.cells[c]
                for v, n in r["views"].items():
                    views[v] = max(views.get(v, 0), n)
                kinds |= r["kinds"]
                pieces |= r["pieces"]
                around |= r["around"]
                shots += r["shots"]
                area = max(area, r["area"])
            arr = np.array(cs, float) * GRID
            out.append({"cells": len(cs), "lo": arr.min(0).tolist(), "hi": (arr.max(0) + GRID).tolist(),
                        "centre": ((arr.min(0) + arr.max(0) + GRID) / 2).round(1).tolist(), "views": views,
                        "kinds": sorted(kinds), "area": round(area, 1), "pieces": sorted(pieces), "around": sorted(around),
                        "best": max(shots, key=lambda s: s[0])})
        return out


def run_island(island, a, log=print):
    items, spec = items_for(island)
    tris, nrm, pid, table = gather(items)
    cells, edges, ctr, radius, lo, hi = island_frame(island, spec, tris)
    V = viewpoints(island, spec, cells, edges, ctr, radius, lo, hi, fast=a.fast, tris=tris, nrm=nrm)
    log(f"{island}: {len(tris)} structural triangles, {len(table)} pieces, {len(V)} views")
    W, H = a.size
    C = Clusters()
    sides: dict = {}
    skipped = 0
    for view in V:
        name, eye, target, fov = view
        res = analyse_view(tris, nrm, pid, np.asarray(eye, float), np.asarray(target, float), fov, W, H, a)
        if res is None:
            skipped += 1
            continue
        for kind, pts, npix, area, pieces, around, centre in res:
            if kind == "entry":
                for key, n in pts.items():
                    sides[key] = sides.get(key, 0) + n
                continue
            C.add(view, kind, pts, npix, area, pieces, around, centre)
    holes = []
    for cl in C.merge():
        if len(cl["views"]) < a.min_views or max(cl["views"].values()) < a.min_pix_best:
            continue
        name = lambda i: f"{table[i][1]}@{table[i][0]}"  # noqa: E731
        cl["pieceNames"] = sorted({name(i) for i in cl["pieces"]})
        cl["aroundNames"] = sorted({name(i) for i in cl["around"]})[:12]
        holes.append(cl)
    holes.sort(key=lambda h: -h["area"])
    log(f"{island}: {len(holes)} holes ({skipped} views skipped: eye inside a piece)")
    for n, h in enumerate(holes):
        log(f"  {island}#{n}: {'+'.join(h['kinds'])} at {h['centre']} ({len(h['views'])} views, {h['area']} studs2, "
            f"best {max(h['views'].values())} px) {', '.join(h['pieceNames'] or h['aroundNames'][:6])}")
    return holes, items, (tris, nrm, pid), sides, table


def shot(items, sc, hole, path, a, size=(960, 540)):
    """The hole's best view, rendered with textures: back-face pixels red, slit pixels yellow, the hole ringed."""
    from compose.render import render
    from PIL import Image, ImageDraw
    npix, view, (cx, cy) = hole["best"]
    name, eye, target, fov = view
    img = np.asarray(render(items, eye, target, size=size, fov=fov)).copy()
    r = masks(*sc, np.asarray(eye, float), np.asarray(target, float), fov, size[0], size[1], a)
    if r is not None:
        back, m = r[4], r[5]
        img[back] = [255, 0, 0]
        img[m & ~back] = (img[m & ~back] * 0.3 + np.array([255, 230, 0]) * 0.7).astype(np.uint8)
    im = Image.fromarray(img)
    d = ImageDraw.Draw(im)
    rr = 30
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=(255, 30, 30), width=2)
    d.rectangle([0, 0, size[0], 20], fill=(24, 22, 48))
    d.text((6, 3), f"{os.path.basename(path)}  {'+'.join(hole['kinds'])} at {hole['centre']}  view {name}",
           fill=(255, 255, 255))
    im.save(path, quality=88)


def parser():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("islands", nargs="*", default=list(ISLANDS))
    ap.add_argument("--fast", action="store_true")
    ap.add_argument("--size", type=int, nargs=2, default=(960, 540))
    ap.add_argument("--min-pix", type=int, default=12, help="pixels in a component in one view")
    ap.add_argument("--min-pix-best", type=int, default=40, help="pixels in a cluster's best view")
    ap.add_argument("--min-views", type=int, default=2)
    ap.add_argument("--min-area", type=float, default=0.4, help="studs^2 a component covers")
    ap.add_argument("--slit-max", type=float, default=3.0, help="widest slit, studs")
    ap.add_argument("--slit-depth", type=float, default=24.0, help="how much deeper a slit is than its sides, studs")
    ap.add_argument("--back-gap", type=float, default=10.0,
                    help="a missing face counts when what shows through it is this much further away, studs")
    ap.add_argument("--json", default=None)
    ap.add_argument("--shots", default=None, help="folder for one image per hole")
    return ap


def main():
    a = parser().parse_args()
    total, report = 0, {}
    for isl in a.islands:
        holes, items, sc, _sides, _table = run_island(isl, a)
        total += len(holes)
        report[isl] = [{k: v for k, v in h.items() if k not in ("pieces", "around", "best")} |
                       {"bestView": [h["best"][1][0], list(map(float, h["best"][1][1])), list(map(float, h["best"][1][2]))]}
                       for h in holes]
        if a.shots:
            os.makedirs(a.shots, exist_ok=True)
            for n, h in enumerate(holes):
                shot(items, sc, h, os.path.join(a.shots, f"{isl}_{n:02d}.jpg"), a, tuple(a.size))
    if a.json:
        with open(a.json, "w") as fh:
            json.dump(report, fh, indent=1)
    print(f"holecheck: {total} holes in {', '.join(a.islands)}")
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
