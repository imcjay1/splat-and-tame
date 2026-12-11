"""Software preview renderer: orthographic three-quarter view of the exported mesh on a sky-blue backdrop.

It renders the same triangles, UVs and atlas that go to Roblox, so a broken UV or a missing face shows up here.
Lighting is a rough stand-in for Roblox's (ambient + one warm sun from the front-right), on top of the baked shade.
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from .mesher import MeshResult
from .palette import Palette

SKY_TOP = np.array([0x7F, 0xC4, 0xFF]) / 255.0
SKY_BOTTOM = np.array([0xD8, 0xF0, 0xFF]) / 255.0
SUN = np.array([0.45, 0.80, -0.40])
SUN = SUN / np.linalg.norm(SUN)
SUN_COLOUR = np.array([1.0, 0.96, 0.90])
FIGURE = (0.55, 0.55, 0.62)  # scale figure: 2 x 5 x 1 studs, the size of a player


def _camera(az_deg: float, el_deg: float):
    az, el = math.radians(az_deg), math.radians(el_deg)
    to_cam = np.array([math.sin(az) * math.cos(el), math.sin(el), -math.cos(az) * math.cos(el)])
    f = -to_cam
    up = np.array([0.0, 1.0, 0.0])
    right = np.cross(f, up)  # f x up, so the image is not mirrored (east on the right looking north)
    right /= np.linalg.norm(right)
    upv = np.cross(right, f)
    return right, upv, f


def _box_tris(x0, y0, z0, x1, y1, z1):
    v = np.array([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
                  [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], float)
    faces = [(0, 3, 2, 1, (0, 0, -1)), (4, 5, 6, 7, (0, 0, 1)), (0, 4, 7, 3, (-1, 0, 0)),
             (1, 2, 6, 5, (1, 0, 0)), (3, 7, 6, 2, (0, 1, 0)), (0, 1, 5, 4, (0, -1, 0))]
    tris, nrm = [], []
    for a, b, c, d, n in faces:
        tris += [[v[a], v[b], v[c]], [v[a], v[c], v[d]]]
        nrm += [n, n]
    return np.array(tris), np.array(nrm, float)


def render(res: MeshResult, palette: Palette, atlas: np.ndarray | None, size: int = 512, ssaa: int = 2,
           az: float = 35.0, el: float = 30.0, figure: bool = True, label: str | None = None,
           offsets: list | None = None) -> Image.Image:
    """offsets: draw the mesh once per (x, y, z) stud offset, to show tileable pieces side by side."""
    right, upv, fwd = _camera(az, el)
    tris, cols, uvs, flat, nrms, unlit = [], [], [], [], [], []
    offsets = [np.zeros(3)] if not offsets else [np.asarray(o, float) for o in offsets]
    for p, off in ((p, o) for o in offsets for p in res.parts):
        t = p.indices.reshape(-1, 3)
        tris.append(p.positions[t] + off)
        nrms.append(p.normals[t[:, 0]])
        if p.textured:
            uvs.append(p.uvs[t])
            flat.append(np.zeros((len(t), 3)))
            cols.append(np.ones(len(t), bool))
        else:
            uvs.append(np.zeros((len(t), 3, 2)))
            flat.append(np.tile(np.array(palette.rgb(p.role)), (len(t), 1)))
            cols.append(np.zeros(len(t), bool))
        unlit.append(np.full(len(t), p.material == "Neon"))
    if figure:
        # player-sized block 1.5 studs right of the asset's bounds, front-aligned
        x0 = res.bounds_max[0] + max(o[0] for o in offsets) + 1.5
        z0 = res.bounds_min[2]
        bt, bn = _box_tris(x0, 0, z0, x0 + 2, 5, z0 + 1)
        tris.append(bt)
        nrms.append(bn)
        uvs.append(np.zeros((len(bt), 3, 2)))
        flat.append(np.tile(np.array(FIGURE), (len(bt), 1)))
        cols.append(np.zeros(len(bt), bool))
        unlit.append(np.zeros(len(bt), bool))
    T = np.concatenate(tris).astype(np.float64)
    N = np.concatenate(nrms).astype(np.float64)
    UV = np.concatenate(uvs).astype(np.float64)
    FL = np.concatenate(flat)
    TX = np.concatenate(cols)
    UL = np.concatenate(unlit)

    S = size * ssaa
    sx = T @ right
    sy = T @ upv
    dz = T @ fwd
    margin = 0.08
    xmin, xmax, ymin, ymax = sx.min(), sx.max(), sy.min(), sy.max()
    scale = (1 - 2 * margin) * S / max(xmax - xmin, ymax - ymin, 1e-6)
    cx, cy = (xmin + xmax) / 2, (ymin + ymax) / 2
    px = (sx - cx) * scale + S / 2
    py = S / 2 - (sy - cy) * scale

    yy = np.linspace(0, 1, S)[:, None]
    img = (SKY_TOP * (1 - yy) + SKY_BOTTOM * yy)[:, None, :].repeat(S, 1).reshape(S, S, 3).copy()
    zbuf = np.full((S, S), np.inf)
    lam = np.clip(N @ SUN, 0, 1)
    light = (0.62 + 0.42 * lam)[:, None] * SUN_COLOUR[None, :]
    light[UL] = 1.0
    AH, AW = (atlas.shape[:2] if atlas is not None else (1, 1))
    atl = atlas.astype(np.float64) / 255.0 if atlas is not None else None

    # back-face cull: faces pointing away from the camera
    vis = (N @ fwd) < 0
    for i in np.nonzero(vis)[0]:
        x = px[i]
        y = py[i]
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
        eps = -1e-6
        inside = (w0 >= eps) & (w1 >= eps) & (w2 >= eps)
        if not inside.any():
            continue
        z = w0 * dz[i, 0] + w1 * dz[i, 1] + w2 * dz[i, 2]
        sub = zbuf[y0:y1 + 1, x0:x1 + 1]
        m = inside & (z < sub - 1e-7)
        if not m.any():
            continue
        sub[m] = z[m]
        if TX[i]:
            u = w0 * UV[i, 0, 0] + w1 * UV[i, 1, 0] + w2 * UV[i, 2, 0]
            v = w0 * UV[i, 0, 1] + w1 * UV[i, 1, 1] + w2 * UV[i, 2, 1]
            tx = np.clip((u * AW).astype(int), 0, AW - 1)
            ty = np.clip((v * AH).astype(int), 0, AH - 1)
            c = atl[ty[m], tx[m]]
        else:
            c = np.tile(FL[i], (int(m.sum()), 1))
        img[y0:y1 + 1, x0:x1 + 1][m] = np.clip(c * light[i], 0, 1)

    out = Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGB")
    if ssaa > 1:
        out = out.resize((size, size), Image.LANCZOS)
    if label:
        dr = ImageDraw.Draw(out)
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", max(11, size // 40))
        except OSError:
            font = ImageFont.load_default()
        dr.text((10, 8), label, fill=(30, 40, 70), font=font)
    return out


def contact_sheet(items: list[tuple[str, Image.Image]], cols: int = 4, cell: int = 384, title: str = "") -> Image.Image:
    rows = math.ceil(len(items) / cols)
    head = 44 if title else 0
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 26) + head), (24, 22, 48))
    dr = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 15)
        tfont = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
    except OSError:
        font = tfont = ImageFont.load_default()
    if title:
        dr.text((14, 10), title, fill=(255, 255, 255), font=tfont)
    for i, (name, im) in enumerate(items):
        r, c = divmod(i, cols)
        x, y = c * cell, head + r * (cell + 26)
        sheet.paste(im.resize((cell, cell), Image.LANCZOS), (x, y))
        dr.text((x + 8, y + cell + 4), name, fill=(235, 232, 255), font=font)
    return sheet
