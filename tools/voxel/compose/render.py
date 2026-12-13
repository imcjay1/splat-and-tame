"""Island renderer for review sheets: every stage layout of an island plus its _island.json (bluffs, massif,
underside) and the landmark assembly, in island coordinates, each stage in its own palette.

Camera maths are mirror-correct (right = forward x up). voxkit/scene.py view_from/view_overhead use up x forward, which
mirrors the image left to right; this module only borrows scene.gather and scene._draw.
"""
from __future__ import annotations

import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from voxkit import scene, layoutfmt  # noqa: E402

from .spec import CELL, HALF, IslandSpec

_cache: dict = {}


def font(size, bold=True):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    try:
        return ImageFont.truetype(f"/usr/share/fonts/truetype/dejavu/{name}", size)
    except OSError:
        return ImageFont.load_default()


def landmark_pieces(island: str):
    d = os.path.join(scene.kit.REPO, "assets", "kit", "assemblies")
    for f in sorted(os.listdir(d)):
        if f.startswith("L_") and f.endswith(".json"):
            a = json.load(open(os.path.join(d, f)))
            if str((a.get("placement") or {}).get("island", a.get("island", ""))).lower() == island.lower():
                pl = a["placement"]["islandLocal"]
                return [{"kit": p["kit"], "p": [0, 0, 0], "yaw": 0} for p in a["pieces"]], np.array(pl, float), a.get("palette")
    return [], np.zeros(3), None


def island_items(spec: IslandSpec, include=None, shell=True, landmark=True, offset=(0, 0, 0)):
    """[(layout-like dict, origin)] for scene.gather, in island coordinates (+ offset)."""
    off = np.array(offset, float)
    out = []
    for sid in spec.stage_ids:
        if include and sid not in include:
            continue
        p = spec.layout_path(sid)
        if not os.path.exists(p):
            continue
        L = layoutfmt.load(p)
        # pieces with their own palette (README "Layout format": pieces[].palette) are drawn in that palette, as
        # BuildStages skins them
        groups: dict = {}
        for pc in L["pieces"]:
            groups.setdefault(pc.get("palette") or L["palette"], []).append(pc)
        for n, (pal, pcs) in enumerate(sorted(groups.items(), key=lambda kv: kv[0] != L["palette"])):
            out.append(({"stageId": sid if n == 0 else f"{sid}_{pal}", "palette": pal, "pieces": pcs,
                         "functional": L["functional"] if n == 0 else {}},
                        np.array(spec.stage_origin(sid), float) + off))
    isl = os.path.join(spec.dir, "_island.json")
    if shell and os.path.exists(isl):
        # every piece BuildStages spawns for the island file, read through layoutfmt: the top-level pieces (massif,
        # rim, underside), `shell {origin, palette, pieces}` (hand-placed shell pieces such as Storm's hero
        # fragments; they were left out of review renders before 13 Dec 2026) and chunks at their origins
        raw = json.load(open(isl))
        I = layoutfmt.normalise_island(raw)
        base = raw.get("palette") or "meadow_a"
        groups = {}
        for pc in (I.get("massif") or []) + (I.get("shell") or []):
            groups.setdefault(((pc.get("palette") or base), (0.0, 0.0, 0.0)), []).append(pc)
        for ch in I.get("chunks") or []:
            for pc in ch["pieces"]:
                groups.setdefault(((pc.get("palette") or ch.get("palette") or base), tuple(ch["origin"])), []).append(pc)
        for n, ((pal, org), pcs) in enumerate(sorted(groups.items())):
            out.append(({"stageId": f"shell_{pal}_{n}", "palette": pal, "pieces": pcs, "functional": {}},
                        np.array(org, float) + off))
    if landmark:
        pcs, pl, pal = landmark_pieces(spec.island)
        # a stage that lists the landmark (landmarkAssembly references) at an offset shows a requested move
        last = spec.layout_path(spec.stage_ids[-1])
        if os.path.exists(last):
            lm = layoutfmt.load(last)["landmarkPieces"]
            if lm:
                o = np.array(spec.stage_origin(spec.stage_ids[-1]), float)
                pl = o + np.array(lm[0]["p"], float)
        lp = spec.params.get("landmark_palette") or pal
        if pcs:
            out.append(({"stageId": "landmark", "palette": lp, "pieces": pcs, "functional": {}}, pl + off))
    return out


def gather_all(items, index):
    T, N, UV, C, TX, textures = [], [], [], [], [], []
    for L, o in items:
        key = (L["stageId"], L["palette"], len(L["pieces"]), json.dumps(L["pieces"][:2]), json.dumps(L["pieces"][-2:]))
        if key not in _cache:
            _cache[key] = scene.gather(L, index)
        t, n, uv, c, tx, texs, pal, miss, fb = _cache[key]
        T.append(t + o)
        N.append(n)
        UV.append(uv)
        C.append(c)
        TX.append(np.where(tx >= 0, tx + len(textures), -1))
        textures += texs
    return (np.concatenate(T), np.concatenate(N), np.concatenate(UV), np.concatenate(C), np.concatenate(TX), textures)


def render(items, eye, target, size=(1600, 900), fov=60.0, ortho=None) -> Image.Image:
    index = scene.piece_index()
    tris, nrm, uvs, cols, tex, textures = gather_all(items, index)
    eye, target = np.array(eye, float), np.array(target, float)
    f = target - eye
    f /= np.linalg.norm(f)
    right = np.cross(f, [0, 1, 0])
    if np.linalg.norm(right) < 1e-6:
        right = np.array([1.0, 0, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, f)
    W, H = size[0] * 2, size[1] * 2
    rel = tris - eye
    depth = rel @ f
    if ortho:
        scale = W / ortho
        sx = W / 2 + (rel @ right) * scale
        sy = H / 2 - (rel @ up) * scale
        keep = (nrm @ f) < 0.05
        depth = depth + 1e4
    else:
        foc = (W / 2) / math.tan(math.radians(fov / 2))
        safe = np.where(depth > 0.5, depth, 1.0)
        sx = W / 2 + foc * (rel @ right) / safe
        sy = H / 2 - foc * (rel @ up) / safe
        keep = (depth > 0.5).all(1) & ((nrm * (tris.mean(1) - eye)).sum(1) < 0)
    img = scene._draw(tris, nrm, uvs, cols, tex, textures, sx, sy, depth, W, H, keep)
    return img.resize(size, Image.LANCZOS)


def label(img, text, small=None):
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, img.width, 26], fill=(24, 22, 48))
    d.text((8, 3), text, fill=(255, 255, 255), font=font(18))
    if small:
        d.rectangle([0, img.height - 22, img.width, img.height], fill=(24, 22, 48))
        d.text((8, img.height - 20), small, fill=(220, 220, 240), font=font(14, False))
    return img


def stage_views(spec: IslandSpec, items, sid, size=440, extra_cells=None):
    """(top-down, entry view, three-quarter) for one stage, rendered in island context."""
    L = layoutfmt.load(spec.layout_path(sid))
    o = np.array(spec.stage_origin(sid), float)
    f = L["functional"]
    g = np.array(f["gateIn"]["p"], float)
    inward = -g / (np.linalg.norm(g) or 1)
    eye = o + g + inward * 6 + np.array([0, 5.5, 0])
    tgt = o + g + inward * 60 + np.array([0, 9, 0])
    entry = render(items, eye, tgt, size=(int(size * 16 / 9), size), fov=70)
    span = extra_cells or [tuple(L["cell"])]
    cx = np.mean([c[0] for c in span]) * CELL + HALF - o[0]
    cz = np.mean([c[1] for c in span]) * CELL + HALF - o[2]
    ext = 150 + 64 * (len(span) - 1)
    ctr = o + np.array([cx, 0, cz])
    top = render(items, ctr + np.array([0, 400, 0.5]), ctr, size=(size, size), ortho=ext)
    out = ctr[[0, 2]] - np.array([2.5 * CELL, 2.5 * CELL])
    out = out / (np.linalg.norm(out) or 1) if np.linalg.norm(out) > 1 else np.array([0.6, 0.8])
    side = np.array([out[0], 0, out[1]])
    q = render(items, ctr + side * (170 + 90 * (len(span) - 1)) + np.array([0, 110, 0]), ctr,
               size=(int(size * 16 / 9), size), fov=60)
    return top, entry, q, L
