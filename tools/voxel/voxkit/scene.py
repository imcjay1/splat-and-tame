"""Stage scene renderer: places kit GLBs from a layout JSON and rasterises them (C) with the stage's area atlas.
Pieces that are not built yet draw as labelled-colour placeholder boxes (magenta = missing kit piece)."""
from __future__ import annotations

import ctypes
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from . import clib, glb, kit, palette as palmod

SKY_TOP = np.array([0x7F, 0xC4, 0xFF]) / 255.0
SKY_BOTTOM = np.array([0xD8, 0xF0, 0xFF]) / 255.0
SUN = np.array([0.45, 0.80, -0.40])
SUN /= np.linalg.norm(SUN)
CLASS_COLOURS = {"XL": (0.85, 0.3, 0.85), "L": (0.9, 0.4, 0.9), "M": (0.95, 0.5, 0.95), "S": (1.0, 0.6, 1.0)}
FUNC_COLOUR = (1.0, 0.85, 0.2)

_glb_cache: dict[str, dict] = {}


def piece_index() -> dict[str, dict]:
    """KitId -> entry (production pieces win over the reference examples)."""
    return kit.all_entries(include_examples=True)


def _rot(yaw: float) -> np.ndarray:
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])  # Roblox CFrame.Angles(0, yaw, 0)


def _box(c, s):
    x0, y0, z0 = np.array(c) - np.array(s) / 2
    x1, y1, z1 = np.array(c) + np.array(s) / 2
    v = np.array([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
                  [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], float)
    f = [(0, 3, 2, 1, (0, 0, -1)), (4, 5, 6, 7, (0, 0, 1)), (0, 4, 7, 3, (-1, 0, 0)), (1, 2, 6, 5, (1, 0, 0)),
         (3, 7, 6, 2, (0, 1, 0)), (0, 1, 5, 4, (0, -1, 0))]
    tris, nrm = [], []
    for a, b, cc, d, n in f:
        tris += [[v[a], v[b], v[cc]], [v[a], v[cc], v[d]]]
        nrm += [n, n]
    return np.array(tris), np.array(nrm, float)


def est_size(piece: dict) -> list[float]:
    if piece.get("est"):
        return piece["est"]
    return {"XL": [16, 24, 16], "L": [8, 14, 8], "M": [4, 4, 4], "S": [2, 1, 2]}.get(piece.get("class"), [4, 4, 4])


def _palette_name(name: str | None) -> str:
    """Layouts may use spec ids (Meadow_B, Meadow_Bb); palette files are lower case (meadow_b, meadow_bb)."""
    if not name:
        return "meadow_a"
    for cand in (name, name.lower()):
        if os.path.exists(os.path.join(palmod.PALETTE_DIR, f"{cand}.json")):
            return cand
    return "meadow_a"


def _piece_texture(meta: dict, pal_name: str, glbdata: dict, shared_atlas):
    """Texture for a piece in this stage: the shared area atlas, its baked texture for the stage palette, or (if it
    was never baked for that palette) the GLB's embedded primary texture."""
    if meta.get("texture") == "shared":
        return shared_atlas, False
    f = (meta.get("files") or {}).get(f"texture:{pal_name}")
    if f and os.path.exists(os.path.join(kit.REPO, f)):
        return np.asarray(Image.open(os.path.join(kit.REPO, f)).convert("RGB")), False
    return glbdata["image"], True


def gather(layout: dict, index: dict[str, dict]):
    """World-space triangles for every piece: tris (n,3,3), normals (n,3), uvs (n,3,2), colour (n,3), texture id
    (n,), the textures, the palette, missing kit ids and pieces shown with a fallback texture."""
    T, N, UV, C, TX = [], [], [], [], []
    pal_name = _palette_name(layout.get("palette"))
    pal = palmod.load(pal_name)
    shared = None
    textures: list[np.ndarray] = []
    tex_ids: dict[str, int] = {}
    missing, fallback = set(), set()
    for pc in layout["pieces"]:
        R = _rot(pc.get("yaw", 0))
        p = np.array(pc["p"], float)
        meta = index.get(pc["kit"])
        if meta and meta["files"].get("glb"):
            path = os.path.join(kit.REPO, meta["files"]["glb"])
            g = _glb_cache.get(path) or glb.read(path)
            _glb_cache[path] = g
            if meta.get("texture") == "shared" and shared is None:
                shared = pal.atlas()
            key = f"{pc['kit']}|{pal_name}"
            if key not in tex_ids:
                img, fb = _piece_texture(meta, pal_name, g, shared)
                if fb:
                    fallback.add(pc["kit"])
                tex_ids[key] = len(textures)
                textures.append(img if img is not None else np.full((1, 1, 3), 255, np.uint8))
            tid = tex_ids[key]
            for mm in g["meshes"]:
                tri = mm["indices"].reshape(-1, 3)
                v = mm["positions"][tri] @ R.T + p
                T.append(v)
                N.append(mm["normals"][tri[:, 0]] @ R.T)
                if mm["textured"]:
                    UV.append(mm["uvs"][tri])
                    C.append(np.ones((len(tri), 3)))
                    TX.append(np.full(len(tri), tid))
                else:
                    UV.append(np.zeros((len(tri), 3, 2)))
                    col = np.array(pal.rgb("Glow")) if mm["neon"] else np.array((mm["colour"] or [1, 1, 1])[:3])
                    C.append(np.tile(col, (len(tri), 1)))
                    TX.append(np.full(len(tri), -1))
        else:
            missing.add(pc["kit"])
            w, h, d = est_size(pc)
            bt, bn = _box((0, h / 2, 0), (w, h, d))
            T.append(bt @ R.T + p)
            N.append(bn @ R.T)
            UV.append(np.zeros((len(bt), 3, 2)))
            C.append(np.tile(CLASS_COLOURS.get(pc.get("class"), (0.9, 0.3, 0.9)), (len(bt), 1)))
            TX.append(np.full(len(bt), -1))
    f = layout.get("functional") or {}
    for key in ("gateIn", "gateOut"):
        if f.get(key):
            bt, bn = _box(np.array(f[key]["p"]) + [0, 0.25, 0], (16, 0.5, 4) if f[key].get("yaw", 0) % 180 == 0 else (4, 0.5, 16))
            T.append(bt); N.append(bn); UV.append(np.zeros((len(bt), 3, 2)))
            C.append(np.tile(FUNC_COLOUR, (len(bt), 1))); TX.append(np.full(len(bt), -1))
    if not T:
        raise SystemExit("empty layout")
    return (np.concatenate(T), np.concatenate(N), np.concatenate(UV), np.concatenate(C), np.concatenate(TX),
            textures, pal, sorted(missing), sorted(fallback))


def _draw(tris, nrm, uvs, cols, tex, textures, sx, sy, depth, W, H, keep):
    lib = clib.load("raster")
    light = (0.60 + 0.45 * np.clip(nrm @ SUN, 0, 1))[:, None]
    yy = np.linspace(0, 1, H)[:, None, None]
    out = np.ascontiguousarray(np.broadcast_to(SKY_TOP * (1 - yy) + SKY_BOTTOM * yy, (H, W, 3)), dtype=np.float32)
    zbuf = np.full((H, W), np.inf, np.float32)
    xy = np.stack([sx, sy], -1)[keep].astype(np.float32)
    z = depth[keep].astype(np.float32)
    uv = uvs[keep].astype(np.float32)
    col = (cols * light)[keep].astype(np.float32)
    tid = tex[keep].astype(np.int32)
    if lib is None:
        raise SystemExit("stage preview needs gcc (voxkit/csrc/raster.c)")
    lib.raster.restype = None
    textures = textures or [np.full((1, 1, 3), 255, np.uint8)]
    packed = np.concatenate([np.ascontiguousarray(t, dtype=np.uint8).reshape(-1) for t in textures])
    sizes = [t.shape[0] * t.shape[1] * 3 for t in textures]
    toff = np.array([0] + list(np.cumsum(sizes)[:-1]), dtype=np.int64)
    tws = np.array([t.shape[1] for t in textures], dtype=np.int32)
    ths = np.array([t.shape[0] for t in textures], dtype=np.int32)
    a = [np.ascontiguousarray(x) for x in (xy, z, uv, col, tid, packed, toff, tws, ths)]
    lib.raster(ctypes.c_int(len(z)), *[ctypes.c_void_p(x.ctypes.data) for x in a],
               ctypes.c_void_p(out.ctypes.data), ctypes.c_void_p(zbuf.ctypes.data), ctypes.c_int(W), ctypes.c_int(H))
    return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")


def view_overhead(layout, index, size=768, az=30.0, el=55.0, extent=136.0):
    tris, nrm, uvs, cols, tex, textures, pal, missing, fallback = gather(layout, index)
    a, e = math.radians(az), math.radians(el)
    to_cam = np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])
    f = -to_cam
    right = np.cross(f, [0, 1, 0]); right /= np.linalg.norm(right)  # f x up: east is on the right looking north
    up = np.cross(right, f)
    S = size * 2
    scale = S / (extent * 1.25)
    sx = (tris @ right) * scale + S / 2
    sy = S / 2 - (tris @ up) * scale - S * 0.05
    depth = tris @ f
    keep = (nrm @ f) < 0.05
    img = _draw(tris, nrm, uvs, cols, tex, textures, sx, sy, depth, S, S, keep)
    return img.resize((size, size), Image.LANCZOS), missing, fallback


def view_from(layout, index, eye, target, size=768, fov=70.0):
    tris, nrm, uvs, cols, tex, textures, pal, missing, fallback = gather(layout, index)
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye; f /= np.linalg.norm(f)
    right = np.cross(f, [0, 1, 0]); right /= np.linalg.norm(right)  # f x up: east is on the right looking north
    up = np.cross(right, f)
    W, H = size * 2, int(size * 2 * 9 / 16)
    rel = tris - eye
    depth = rel @ f
    foc = (W / 2) / math.tan(math.radians(fov / 2))
    safe = np.where(depth > 0.3, depth, 1.0)
    sx = W / 2 + foc * (rel @ right) / safe
    sy = H / 2 - foc * (rel @ up) / safe
    keep = (depth > 0.3).all(1) & ((nrm * (tris.mean(1) - eye)).sum(1) < 0)
    img = _draw(tris, nrm, uvs, cols, tex, textures, sx, sy, depth, W, H, keep)
    return img.resize((size, int(size * 9 / 16)), Image.LANCZOS), missing, fallback


def label(img: Image.Image, text: str) -> Image.Image:
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 15)
    except OSError:
        font = ImageFont.load_default()
    d.rectangle([0, 0, img.width, 24], fill=(24, 22, 48))
    d.text((8, 4), text, fill=(240, 238, 255), font=font)
    return img
