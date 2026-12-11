"""Scene composer for the terrain contact sheet: place several kit pieces (with yaw) in one software render, using the
exact exported meshes (closed sides included) and each piece's own baked atlas. Used for the 3x3 patch test and the
cliff ring test. Yaw follows Roblox: x' = x cos + z sin, z' = -x sin + z cos (rotation about +Y)."""
from __future__ import annotations

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, HERE)

from voxkit import kit, mesher, palette as palmod, render  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402
import _build  # noqa: E402,F401  (patches kit.load_def / list_defs for the subfolders)

_cache = {}


def load_piece(asset: str, pal: str):
    key = (asset, pal)
    if key in _cache:
        return _cache[key]
    base = asset
    params = {}
    for d in kit.list_defs():
        for a, p in kit.expand(d):
            if a == asset:
                base, params = d, p
    mod = kit.load_def(base)
    meta = dict(mod.META)
    tile = kit.CONFIG["tileVoxels"]
    W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
    seed = kit._seed(asset) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    ctx = kit.Ctx(asset, params, kit.CONFIG["voxelSize"], tile, np.random.default_rng(seed), seed)
    mod.build(g, ctx)
    if asset.startswith('K_Cloud'):
        pal = {'meadow': 'meadow_a', 'storm': 'storm_b'}.get(pal, pal)  # cloud roles live in the stage palettes (v3)
    p = palmod.load(pal)
    res = mesher.mesh(g, p.materials, kit.CONFIG["voxelSize"], closed=tuple(meta.get("closed", ())),
                      k=kit.CONFIG.get("texelsPerVoxel", 4), name=asset)
    atl = mesher.bake(g, res, p, ao=kit.CONFIG.get("ao", True))
    _cache[key] = (res, atl, p, meta)
    return _cache[key]


def rot(v, yaw):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    x, y, z = v[..., 0], v[..., 1], v[..., 2]
    return np.stack([x * c + z * s, y, -x * s + z * c], -1)


def render_scene(items, pal: str, size=1024, az=35.0, el=32.0, label="", ssaa=2, figure=None, bg=None, crop=None):
    """items: list of (asset, (x, y, z) pivot position in studs, yaw degrees). Pieces of the same palette only."""
    right, upv, fwd = render._camera(az, el)
    T, N, UV, FL, TX, UL, AI = [], [], [], [], [], [], []
    atlases = []
    for asset, pos, yaw in items:
        res, atl, p, meta = load_piece(asset, pal)
        ai = len(atlases)
        atlases.append(atl)
        for part in res.parts:
            t = part.indices.reshape(-1, 3)
            P = rot(part.positions[t].astype(np.float64), yaw) + np.asarray(pos, float)
            T.append(P)
            N.append(rot(part.normals[t[:, 0]].astype(np.float64), yaw))
            n = len(t)
            if part.textured:
                UV.append(part.uvs[t])
                FL.append(np.zeros((n, 3)))
                TX.append(np.ones(n, bool))
            else:
                UV.append(np.zeros((n, 3, 2)))
                FL.append(np.tile(np.array(p.rgb(part.role)), (n, 1)))
                TX.append(np.zeros(n, bool))
            UL.append(np.full(n, part.material == "Neon"))
            AI.append(np.full(n, ai))
    if figure:
        bt, bn = render._box_tris(figure[0], figure[1], figure[2], figure[0] + 2, figure[1] + 5, figure[2] + 1)
        T.append(bt); N.append(bn); UV.append(np.zeros((len(bt), 3, 2)))
        FL.append(np.tile(np.array(render.FIGURE), (len(bt), 1))); TX.append(np.zeros(len(bt), bool))
        UL.append(np.zeros(len(bt), bool)); AI.append(np.full(len(bt), -1))
    T = np.concatenate(T); N = np.concatenate(N); UV = np.concatenate(UV); FL = np.concatenate(FL)
    TX = np.concatenate(TX); UL = np.concatenate(UL); AI = np.concatenate(AI)
    S = size * ssaa
    sx, sy, dz = T @ right, T @ upv, T @ fwd
    if crop is None:
        xmin, xmax, ymin, ymax = sx.min(), sx.max(), sy.min(), sy.max()
    else:
        xmin, xmax, ymin, ymax = crop
    margin = 0.05
    scale = (1 - 2 * margin) * S / max(xmax - xmin, ymax - ymin, 1e-6)
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2
    px = (sx - cx) * scale + S / 2
    py = S / 2 - (sy - cy) * scale
    top, bot = (bg or (render.SKY_TOP, render.SKY_BOTTOM))
    yy = np.linspace(0, 1, S)[:, None]
    img = (top * (1 - yy) + bot * yy)[:, None, :].repeat(S, 1).reshape(S, S, 3).copy()
    zbuf = np.full((S, S), np.inf)
    lam = np.clip(N @ render.SUN, 0, 1)
    light = (0.62 + 0.42 * lam)[:, None] * render.SUN_COLOUR[None, :]
    light[UL] = 1.0
    atl = [a.astype(np.float64) / 255.0 if a is not None else None for a in atlases]
    vis = (N @ fwd) < 0
    for i in np.nonzero(vis)[0]:
        x, y = px[i], py[i]
        x0, x1 = int(max(0, math.floor(x.min()))), int(min(S - 1, math.ceil(x.max())))
        y0, y1 = int(max(0, math.floor(y.min()))), int(min(S - 1, math.ceil(y.max())))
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
            a = atl[AI[i]]
            AH, AW = a.shape[:2]
            u = w0 * UV[i, 0, 0] + w1 * UV[i, 1, 0] + w2 * UV[i, 2, 0]
            v = w0 * UV[i, 0, 1] + w1 * UV[i, 1, 1] + w2 * UV[i, 2, 1]
            c = a[np.clip((v * AH).astype(int), 0, AH - 1)[m], np.clip((u * AW).astype(int), 0, AW - 1)[m]]
        else:
            c = np.tile(FL[i], (int(m.sum()), 1))
        img[y0:y1 + 1, x0:x1 + 1][m] = np.clip(c * light[i], 0, 1)
    out = Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGB")
    if ssaa > 1:
        out = out.resize((size, size), Image.LANCZOS)
    if label:
        dr = ImageDraw.Draw(out)
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", max(12, size // 38))
        except OSError:
            font = ImageFont.load_default()
        dr.text((12, 10), label, fill=(30, 40, 70), font=font)
    return out
