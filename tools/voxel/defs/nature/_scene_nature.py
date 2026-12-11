"""Multi-piece software renderer for the nature contact sheet and the grove test.

Same lighting and rasteriser as voxkit/render.py, but many meshes (each with its own palette atlas) in one scene, a
yaw per piece, a flat ground slab and soft canopy shadows. Pure preview: nothing here is exported."""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import _nature_build as nb  # noqa: F401  (points voxkit at this folder)
from voxkit import kit, mesher, palette as palmod, render
from voxkit.grid import VoxelGrid

_cache: dict = {}


def load(name: str, pal: str):
    """Mesh and bake an asset (e.g. N_Tree_Puff_M_A) with a palette; cached."""
    key = (name, pal)
    if key in _cache:
        return _cache[key]
    for d in kit.list_defs():
        for asset, params in kit.expand(d):
            if asset == name:
                mod = kit.load_def(d)
                meta = dict(mod.META)
                voxel = meta.get("voxel", 0.5)
                W, H, D = meta["size"](params, kit.CONFIG["tileVoxels"]) if callable(meta["size"]) else meta["size"]
                seed = kit._seed(asset) + int(params.get("seed", 0))
                g = VoxelGrid(W, H, D, seed=seed)
                mod.build(g, kit.Ctx(asset, params, voxel, kit.CONFIG["tileVoxels"], np.random.default_rng(seed), seed))
                p = palmod.load(pal)
                res = mesher.mesh(g, p.materials, voxel, closed=(), k=kit.CONFIG.get("texelsPerVoxel", 4), name=asset)
                atl = mesher.bake(g, res, p, ao=True)
                _cache[key] = (res, atl, p)
                return _cache[key]
    raise KeyError(name)


def _yaw(v, deg):
    a = math.radians(deg)
    c, s = round(math.cos(a)), round(math.sin(a))
    x, y, z = v[..., 0], v[..., 1], v[..., 2]
    return np.stack([c * x + s * z, y, -s * x + c * z], axis=-1)


def _box(x0, y0, z0, x1, y1, z1):
    return render._box_tris(x0, y0, z0, x1, y1, z1)


def render_scene(items, size=(1200, 900), az=32.0, el=28.0, ssaa=2, ground=None, shadows=(), figure=None,
                 pal="meadow", title=None, fit=None):
    """items: [(asset, palette, (x, y, z) studs, yaw_degrees)]. ground: (x0, z0, x1, z1, extras) slab in studs, drawn from
    the palette's grass role; extras = [(role, x0, z0, x1, z1, height)] for path or water strips.
    shadows: [(x, z, rx, rz)] ellipse-ish dark patches. figure: (x, z) of a 2 x 5 stud player block."""
    right, upv, fwd = render._camera(az, el)
    P = palmod.load(pal)
    tris, nrms, uvs, flats, tex, unlit, atl_id = [], [], [], [], [], [], []
    atlases = []

    def add_flat(bt, bn, rgb):
        tris.append(bt); nrms.append(bn); uvs.append(np.zeros((len(bt), 3, 2)))
        flats.append(np.tile(np.array(rgb), (len(bt), 1))); tex.append(np.zeros(len(bt), bool))
        unlit.append(np.zeros(len(bt), bool)); atl_id.append(np.full(len(bt), -1))

    if ground:
        x0, z0, x1, z1, extras = ground
        bt, bn = _box(x0, -2.0, z0, x1, 0.0, z1)
        add_flat(bt, bn, P.rgb("grass"))
        bt, bn = _box(x0, -6.0, z0, x1, -2.0, z1)
        add_flat(bt, bn, P.rgb("soil"))
        for role, ex0, ez0, ex1, ez1, h in extras:
            bt, bn = _box(ex0, 0.0, ez0, ex1, h, ez1)
            add_flat(bt, bn, P.rgb(role))
    for sx, sz, rx, rz in shadows:
        for i, (f, hgt) in enumerate(((1.0, 0.06), (0.62, 0.1))):
            bt, bn = _box(sx - rx * f, 0.0, sz - rz * f, sx + rx * f, hgt, sz + rz * f)
            add_flat(bt, bn, P.rgb("grass.shade") if i == 0 else tuple(c * 0.86 for c in P.rgb("grass.shade")))
    for asset, apal, (ox, oy, oz), yaw in items:
        res, atl, p = load(asset, apal)
        k = len(atlases)
        atlases.append(atl)
        for part in res.parts:
            t = part.indices.reshape(-1, 3)
            T = _yaw(part.positions[t], yaw) + np.array([ox, oy, oz])
            N = _yaw(part.normals[t[:, 0]], yaw)
            tris.append(T); nrms.append(N)
            if part.textured:
                uvs.append(part.uvs[t]); flats.append(np.zeros((len(t), 3))); tex.append(np.ones(len(t), bool))
                atl_id.append(np.full(len(t), k))
            else:
                uvs.append(np.zeros((len(t), 3, 2))); flats.append(np.tile(np.array(p.rgb(part.role)), (len(t), 1)))
                tex.append(np.zeros(len(t), bool)); atl_id.append(np.full(len(t), -1))
            unlit.append(np.full(len(t), part.material == "Neon"))
    if figure:
        bt, bn = _box(figure[0] - 1, 0, figure[1] - 0.5, figure[0] + 1, 5, figure[1] + 0.5)
        add_flat(bt, bn, render.FIGURE)
    T = np.concatenate(tris).astype(np.float64)
    N = np.concatenate(nrms).astype(np.float64)
    UV = np.concatenate(uvs).astype(np.float64)
    FL = np.concatenate(flats)
    TX = np.concatenate(tex)
    UL = np.concatenate(unlit)
    AID = np.concatenate(atl_id)

    W_, H_ = size
    SW, SH = W_ * ssaa, H_ * ssaa
    sx, sy, dz = T @ right, T @ upv, T @ fwd
    if fit is None:
        xmin, xmax, ymin, ymax = sx.min(), sx.max(), sy.min(), sy.max()
    else:
        xmin, xmax, ymin, ymax = fit
    margin = 0.04
    scale = (1 - 2 * margin) * min(SW / max(xmax - xmin, 1e-6), SH / max(ymax - ymin, 1e-6))
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2
    px = (sx - cx) * scale + SW / 2
    py = SH / 2 - (sy - cy) * scale
    yy = np.linspace(0, 1, SH)[:, None]
    img = (render.SKY_TOP * (1 - yy) + render.SKY_BOTTOM * yy)[:, None, :].repeat(SW, 1).reshape(SH, SW, 3).copy()
    zbuf = np.full((SH, SW), np.inf)
    lam = np.clip(N @ render.SUN, 0, 1)
    light = (0.62 + 0.42 * lam)[:, None] * render.SUN_COLOUR[None, :]
    light[UL] = 1.0
    atl = [a.astype(np.float64) / 255.0 for a in atlases]
    vis = (N @ fwd) < 0
    for i in np.nonzero(vis)[0]:
        x, y = px[i], py[i]
        x0, x1 = int(max(0, math.floor(x.min()))), int(min(SW - 1, math.ceil(x.max())))
        y0, y1 = int(max(0, math.floor(y.min()))), int(min(SH - 1, math.ceil(y.max())))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
        if abs(d) < 1e-12:
            continue
        w1 = ((gx - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (gy - y[0])) / d
        w2 = ((x[1] - x[0]) * (gy - y[0]) - (gx - x[0]) * (y[1] - y[0])) / d
        w0 = 1 - w1 - w2
        inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not inside.any():
            continue
        z = w0 * dz[i, 0] + w1 * dz[i, 1] + w2 * dz[i, 2]
        sub = zbuf[y0:y1 + 1, x0:x1 + 1]
        m = inside & (z < sub - 1e-7)
        if not m.any():
            continue
        sub[m] = z[m]
        if TX[i]:
            a = atl[AID[i]]
            AH, AW = a.shape[:2]
            u = w0 * UV[i, 0, 0] + w1 * UV[i, 1, 0] + w2 * UV[i, 2, 0]
            v = w0 * UV[i, 0, 1] + w1 * UV[i, 1, 1] + w2 * UV[i, 2, 1]
            c = a[np.clip((v * AH).astype(int), 0, AH - 1)[m], np.clip((u * AW).astype(int), 0, AW - 1)[m]]
        else:
            c = np.tile(FL[i], (int(m.sum()), 1))
        img[y0:y1 + 1, x0:x1 + 1][m] = np.clip(c * light[i], 0, 1)
    out = Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGB")
    if ssaa > 1:
        out = out.resize((W_, H_), Image.LANCZOS)
    return out
