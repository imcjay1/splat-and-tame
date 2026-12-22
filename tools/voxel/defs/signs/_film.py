"""Draws assembled signs: pieces from their built GLBs, posed by any matrices, in perspective. Used for the contact
sheets and the filmstrips (python3 tools/voxel/defs/signs/_run.py ...)."""
from __future__ import annotations

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, HERE)
from voxkit import glb, kit, palette as palmod, scene  # noqa: E402

def _np():
    return np


_ents, _glb, _atlas, _pal = {}, {}, {}, {}


def pal(n):
    if n not in _pal:
        _pal[n] = palmod.load(n)
    return _pal[n]


def atlas(n):
    if n not in _atlas:
        _atlas[n] = pal(n).atlas()
    return _atlas[n]


def T(x=0, y=0, z=0):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


def R(rx=0, ry=0, rz=0):
    """Roblox CFrame.Angles(rx, ry, rz): X then Y then Z, radians."""
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    m = np.eye(4)
    m[:3, :3] = X @ Y @ Z
    return m


VIEW = R(0, math.pi, 0)  # sign frame -> reader's frame (+x right, +y up, +z toward the reader)


def meshes(kid, palette=None):
    import json
    if kid not in _ents:
        _ents[kid] = json.load(open(os.path.join(kit.KIT, "entries", kid + ".json")))
        _glb[kid] = glb.read(os.path.join(kit.REPO, _ents[kid]["files"]["glb"]))
    e = _ents[kid]
    p = palette or e["palettes"][0]
    if e["texture"] == "shared":
        tex = atlas(p)
    else:
        f = e["files"].get(f"texture:{p}") or e["files"].get(f"texture:{e['palettes'][0]}")
        tex = np.asarray(Image.open(os.path.join(kit.REPO, f)).convert("RGB"))
    return e, _glb[kid], tex, p


def box(size, m, colour):
    t, n = scene._box((0, 0, 0), size)
    return ("box", t, n, m, colour)


def draw(items, eye, target, w=960, h=540, fov=60.0, ss=2, far=None):
    """items: (kitId, 4x4 world matrix[, palette[, skip parts]]) or box(...). eye, target: world studs."""
    Ts, N, UV, C, TX, tex, ids = [], [], [], [], [], [], {}
    for it in items:
        if it[0] == "box":
            _, t, n, m, col = it
            Ts.append(t @ m[:3, :3].T + m[:3, 3]); N.append(n @ m[:3, :3].T); UV.append(np.zeros((len(t), 3, 2)))
            C.append(np.tile(col, (len(t), 1))); TX.append(np.full(len(t), -1))
            continue
        kid, m = it[0], it[1]
        e, g, tx, p = meshes(kid, it[2] if len(it) > 2 else None)
        key = (kid if e["texture"] != "shared" else "@", p)
        if key not in ids:
            ids[key] = len(tex); tex.append(tx)
        for mm in g["meshes"]:
            tri = mm["indices"].reshape(-1, 3)
            Ts.append(mm["positions"][tri] @ m[:3, :3].T + m[:3, 3])
            N.append(mm["normals"][tri[:, 0]] @ m[:3, :3].T)
            if mm["textured"]:
                UV.append(mm["uvs"][tri]); C.append(np.ones((len(tri), 3))); TX.append(np.full(len(tri), ids[key]))
            else:
                col = np.array(pal(p).rgb("glow")) * 1.9 if mm["neon"] else np.array((mm["colour"] or [1, 1, 1])[:3])
                UV.append(np.zeros((len(tri), 3, 2))); C.append(np.tile(col, (len(tri), 1))); TX.append(np.full(len(tri), -1))
    tris, nrm, uvs, cols, tx = map(np.concatenate, (Ts, N, UV, C, TX))
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye; f /= np.linalg.norm(f)
    right = np.cross(f, [0, 1, 0]); right /= np.linalg.norm(right)
    up = np.cross(right, f)
    W, Hh = w * ss, h * ss
    rel = tris - eye
    d = rel @ f
    foc = (Hh / 2) / math.tan(math.radians(fov / 2))
    safe = np.where(d > 0.3, d, 1.0)
    sx, sy = W / 2 + foc * (rel @ right) / safe, Hh / 2 - foc * (rel @ up) / safe
    keep = (d > 0.3).all(1) & ((nrm * (tris.mean(1) - eye)).sum(1) < 0)
    # the scene's sun follows the camera a little so fronts are lit whichever way a sign faces
    sun = scene.SUN
    scene.SUN = (lambda v: v / np.linalg.norm(v))(np.array([0.35, 0.8, 0.0]) - 0.55 * np.array([f[0], 0, f[2]]) + 0.2 * right)
    img = scene._draw(tris, nrm, uvs, cols, tx, tex, sx, sy, d, W, Hh, keep)
    scene.SUN = sun
    return img.resize((w, h), Image.LANCZOS)


def font(n):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", n)
    except OSError:
        return ImageFont.load_default()


def sheet(cells, cols, title="", pad=6):
    """cells: [(caption, image)]"""
    w, h = cells[0][1].size
    rows = math.ceil(len(cells) / cols)
    head = 40 if title else 0
    out = Image.new("RGB", (cols * (w + pad) + pad, head + rows * (h + 24 + pad) + pad), (24, 22, 48))
    d = ImageDraw.Draw(out)
    if title:
        d.text((12, 9), title, fill=(255, 255, 255), font=font(20))
    for i, (cap, im) in enumerate(cells):
        x, y = pad + (i % cols) * (w + pad), head + pad + (i // cols) * (h + 24 + pad)
        out.paste(im, (x, y))
        d.text((x + 6, y + h + 4), cap, fill=(235, 232, 255), font=font(13))
    return out
