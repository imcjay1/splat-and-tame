"""Review sheets for an island: island views (from the arrival side, from the side, at eye height off the arrival,
underside from below) and per stage an entry view and a three-quarter view with its budget line."""
from __future__ import annotations

import os

import numpy as np
from PIL import Image, ImageDraw

from voxkit import layoutfmt  # noqa: E402

from .core import piece_stats
from .render import font, island_items, label, render, stage_views
from .spec import CELL, IslandSpec

BG = (24, 22, 48)


def stage_line(L) -> str:
    st = piece_stats(L["pieces"])
    return f"{st['tris'] // 1000}k tris, {st['meshParts']} parts, {st['unique']} meshes, {len(L.get('collision', L.get('collisionSlabs', [])))} slabs"


def stage_pngs(spec: IslandSpec, ids, outdir, info=None):
    os.makedirs(outdir, exist_ok=True)
    items = island_items(spec)
    for sid in ids:
        span = [tuple(spec.stage(sid)["cell"])] + (spec.summit_cells if sid == spec.stage_ids[-1] else [])
        top, entry, q, L = stage_views(spec, items, sid, extra_cells=span)
        sheet = Image.new("RGB", (top.width + entry.width, top.height * 2), BG)
        sheet.paste(label(top, f"{sid} top-down"), (0, 0))
        sheet.paste(label(entry, f"{sid} from the entry gate"), (top.width, 0))
        sheet.paste(label(q, f"{sid} three-quarter", stage_line(L)), (top.width, top.height))
        sheet.save(os.path.join(outdir, f"{sid}.png"))
        print("view", sid)


def island_sheet(spec: IslandSpec, out, info=None, title=None, views=None, cols=5):
    """views: [(caption, eye, target, fov)] in island coordinates; defaults suit an island entered from the south."""
    info = info or {}
    items = island_items(spec)
    c = np.array([2.5 * CELL, 40, 2.5 * CELL])
    views = views or [
        ("from the arrival side (south)", (60, 360, 1040), tuple(c), 55),
        ("from the east", (1080, 300, 420), tuple(c), 55),
        ("arriving (eye 14 studs up, 200 studs out)", (368, 14, 900), (320, 60, 300), 60),
        ("underside from below the south-east", (980, -200, 1100), (320, -40, 320), 55),
    ]
    W = 2560
    big = [render(items, np.array(e, float), np.array(t, float), size=(1270, 760), fov=f) for _, e, t, f in views]
    tile_w, tile_h = 508, 286
    rows = (len(spec.stage_ids) + cols - 1) // cols
    head = 70
    H = head + 2 * 770 + 20 + rows * (tile_h * 2 + 40) + 20
    S = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(S)
    d.text((20, 16), title or f"{spec.island} layout (tools/voxel/compose; mirror-corrected renders, Studio renders palettes paler)",
           fill=(255, 255, 255), font=font(28))
    for n, (img, (cap, *_r)) in enumerate(zip(big, views)):
        x, y = (n % 2) * 1290, head + (n // 2) * 770
        S.paste(img, (x, y))
        d.text((x + 10, y + 6), cap, fill=(255, 255, 255), font=font(20))
    y = head + 2 * 770 + 20
    for n, sid in enumerate(spec.stage_ids):
        span = [tuple(spec.stage(sid)["cell"])] + (spec.summit_cells if sid == spec.stage_ids[-1] else [])
        top, entry, q, L = stage_views(spec, items, sid, size=286, extra_cells=span)
        r, col = divmod(n, cols)
        x0, y0 = col * 512, y + r * (tile_h * 2 + 40)
        S.paste(entry.resize((tile_w, tile_h)), (x0, y0 + 34))
        S.paste(q.resize((tile_w, tile_h)), (x0, y0 + 34 + tile_h))
        d.text((x0 + 4, y0 + 2), f"{sid} {spec.stage(sid).get('name', '')}", fill=(255, 255, 255), font=font(17))
        d.text((x0 + 4, y0 + 20), f"{info.get(sid, '')}  |  {stage_line(L)}", fill=(210, 210, 235), font=font(12, False))
        print("sheet", sid)
    S = S.resize((2048, int(S.height * 2048 / W)), Image.LANCZOS)
    S.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(out, optimize=True)
    print(out, S.size)


# Exterior review (rock1 kit): the island's rim and underside from the places players see them. Island-local frame;
# the hub sits south of every island (world origin), so "hub" looks north from the hub's north edge at plaza height.
EXTERIOR_VIEWS = {
    "side": ((-420, 60, 900), (320, -40, 320), 50, "side, from the south-west at rim height"),
    "below": ((900, -420, 1000), (320, -60, 320), 55, "from below the south-east (glide paths)"),
    "hub": ((330, 26, 820), (330, 0, 480), 70, "from the hub (plaza north edge, eye 26 up)"),
    "corner": ((-150, 20, 790), (60, -20, 580), 55, "the south-west corner, rim and underside"),
}


def exterior_views(spec: IslandSpec, prefix: str, views=None, size=(1600, 900)):
    """<prefix>_<view>.png for each view (EXTERIOR_VIEWS by default), labelled."""
    items = island_items(spec)
    for name, (eye, tgt, fov, cap) in (views or EXTERIOR_VIEWS).items():
        img = render(items, np.array(eye, float), np.array(tgt, float), size=size, fov=fov)
        label(img, f"{spec.island}: {cap}")
        img.save(f"{prefix}_{name}.png", optimize=True)
        print(f"{prefix}_{name}.png")
