#!/usr/bin/env python3
"""Palette contact sheets: rows = palette, columns = proof asset, plus a sky swatch and role chips per row.

  python3 tools/voxel/palettes/sheets.py                 # meadow, candy and draft sheets into assets/kit/previews/
  python3 tools/voxel/palettes/sheets.py meadow          # one sheet
Renders with the pipeline's own mesher, baker and software renderer (nothing is written but the sheets). The sky behind
each render is that palette's own sky, so the row shows the asset the way its lighting preset should leave it."""
from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(HERE)
REPO = os.path.dirname(os.path.dirname(TOOLS))
sys.path.insert(0, HERE)
sys.path.insert(0, TOOLS)
import palkit as pk  # noqa: E402
from voxkit import kit, mesher, render  # noqa: E402
from voxkit import palette as palmod  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402

ASSETS = ["T_Ground_Flat", "T_Cliff_Straight_H8", "T_Path_Straight", "N_Tree_Puff_M", "N_Rock_M", "O_OutpostHut", "G_GateArch"]
SHEETS = {
    "meadow": ("palettes_meadow_v2.png", ["hub"] + [f"meadow_{k}{b}" for k in "abcde" for b in ("", "b")],
               "Splat and Tame palettes v2: Puffmeadow (hub + areas A to E, main and b sub-variant)"),
    "candy": ("palettes_candy_v3.png", [f"candy_{k}{b}" for k in "abcde" for b in ("", "b")],
              "Splat and Tame palettes v3: Sugar Shelf (areas A to E, main and b sub-variant)"),
    "crystal": ("palettes_crystal_v3.png", [f"crystal_{k}{b}" for k in "abcde" for b in ("", "b")],
                "Splat and Tame palettes v3: Glassreach (areas A to E, main and b sub-variant)"),
    "storm": ("palettes_storm_v4.png", [f"storm_{k}{b}" for k in "abcde" for b in ("", "b")],
              "Splat and Tame palettes v4: Thunderhead (areas A to E, main and b sub-variant)"),
}
CELL = 270
LABEL_W, SKY_W = 250, 150
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def prep(def_name):
    mod = kit.load_def(def_name)
    asset, params = kit.expand(def_name)[0]
    meta = dict(mod.META)
    meta.update(params.get("meta", {}))
    v, tile = kit.CONFIG["voxelSize"], kit.CONFIG["tileVoxels"]
    W, H, D = meta["size"](params, tile) if callable(meta["size"]) else meta["size"]
    seed = kit._seed(asset) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    mod.build(g, kit.Ctx(asset, params, v, tile, np.random.default_rng(seed), seed))
    base = palmod.load("meadow")
    k = kit.CONFIG.get("texelsPerVoxel", 4)
    res = mesher.mesh(g, base.materials, v, closed=tuple(meta.get("closed", ())), k=k, name=asset)
    offs, pres = None, res
    if meta.get("preview_tile"):
        nx, nz = meta["preview_tile"]
        pres = mesher.mesh(g, base.materials, v, closed=(), k=k, name=asset)
        offs = [((i - (nx - 1) / 2) * W * v, 0, (j - (nz - 1) / 2) * D * v) for i in range(nx) for j in range(nz)]
    return asset, g, pres, offs


def render_one(prepped, pal, sky):
    asset, g, pres, offs = prepped
    atl = mesher.bake(g, pres, pal, ao=kit.CONFIG.get("ao", True))
    render.SKY_TOP = np.array(pk.h2rgb(sky[0]))
    render.SKY_BOTTOM = np.array(pk.h2rgb(sky[1]))
    return render.render(pres, pal, atl, size=CELL, figure=True, label=None, offsets=offs)


def chip_row(dr, x, y, hexes, size=22, gap=4):
    for h in hexes:
        dr.rectangle([x, y, x + size, y + size], fill=h, outline=(20, 18, 40))
        x += size + gap


def make(key):
    fname, names, title = SHEETS[key]
    prepped = [prep(a) for a in ASSETS]
    head = 104
    W = LABEL_W + SKY_W + CELL * len(ASSETS)
    Hh = head + CELL * len(names)
    sheet = Image.new("RGB", (W, Hh), (24, 22, 48))
    dr = ImageDraw.Draw(sheet)
    f = lambda s, b=False: ImageFont.truetype(BOLD if b else FONT, s)
    dr.text((14, 10), title, fill=(255, 255, 255), font=f(22, True))
    dr.text((14, 42), "Rows: palette. Columns: sky swatch (zenith to horizon, with fog and ambient chips), then the proof batch. "
            "Backdrop of each render is that palette's sky. Software render: judge final colour in Studio.", fill=(200, 196, 235), font=f(12))
    dr.text((14, 62), "Chips left to right: grass, soil, rock, stone, path, leaf, wood, bark, roof, accent, accent2. Third row: metal, gold, window, water, ice, glass, cloud, cloud grey, cloud dark, scorch. Fourth row: choc, choc light, sky, berry, orange, jelly x3, water.", fill=(200, 196, 235), font=f(12))
    for i, a in enumerate(ASSETS):
        dr.text((LABEL_W + SKY_W + i * CELL + 8, head - 22), a, fill=(235, 232, 255), font=f(13, True))
    for r, n in enumerate(names):
        j = json.load(open(os.path.join(HERE, f"{n}.json")))
        pal = palmod.load(n)
        lt = j["lighting"]
        y = head + r * CELL
        dr.rectangle([0, y, W, y + CELL], fill=(24, 22, 48) if r % 2 == 0 else (32, 29, 60))
        dr.text((14, y + 12), n, fill=(255, 255, 255), font=f(18, True))
        dr.text((14, y + 38), j["title"] + (" (b)" if j["variant"] == "sub" else ""), fill=(235, 232, 255), font=f(14))
        st = j["stages"]
        dr.text((14, y + 58), ("stages " + ",".join(map(str, st))) if st else "hub", fill=(200, 196, 235), font=f(12))
        dr.text((14, y + 76), f"grass L* {pk.L(pal.hex('grass')):.0f}  {pal.hex('grass')}", fill=(200, 196, 235), font=f(12))
        chip_row(dr, 14, y + 100, [pal.hex(k) for k in ("grass", "soil", "rock", "stone", "path", "leaf")], 24)
        chip_row(dr, 14, y + 132, [pal.hex(k) for k in ("wood", "bark", "roof", "accent", "accent2")], 24)
        chip_row(dr, 14, y + 164, [pal.hex(k) for k in ("metal", "gold", "window", "water", "ice", "glass", "cloud", "cloud_grey", "cloud_dark", "scorch")], 17, 3)
        chip_row(dr, 14, y + 190, [pal.hex(k) for k in ("choc", "choc.light", "sky", "berry", "orange", "jelly", "jelly_lime", "jelly_blue", "water")], 17, 3)
        dr.text((14, y + 214), f"clock {lt['clockTime']}  density {lt['densityDelta']:+.2f}", fill=(200, 196, 235), font=f(12))
        dr.text((14, y + 232), f"sat {lt['saturationDelta']:+.2f}", fill=(200, 196, 235), font=f(12))
        # sky swatch: vertical gradient, then fog and ambient chips
        sx = LABEL_W
        top, hor = np.array(pk.h2rgb(lt["skyTop"])), np.array(pk.h2rgb(lt["skyHorizon"]))
        grad = np.linspace(0, 1, CELL - 60)[:, None, None]
        arr = (top * (1 - grad) + hor * grad) * np.ones((1, SKY_W - 24, 1))
        sheet.paste(Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGB"), (sx + 6, y + 8))
        dr.text((sx + 10, y + 12), lt["skyTop"], fill=(20, 30, 60), font=f(11, True))
        dr.text((sx + 10, y + CELL - 78), lt["skyHorizon"], fill=(20, 30, 60), font=f(11, True))
        dr.rectangle([sx + 6, y + CELL - 48, sx + 6 + 56, y + CELL - 10], fill=lt["fog"], outline=(20, 18, 40))
        dr.rectangle([sx + 68, y + CELL - 48, sx + 68 + 56, y + CELL - 10], fill=lt["outdoorAmbient"], outline=(20, 18, 40))
        dr.text((sx + 10, y + CELL - 44), "fog", fill=(20, 30, 60), font=f(11, True))
        dr.text((sx + 72, y + CELL - 44), "amb", fill=(255, 255, 255), font=f(11, True))
        sky = (lt["skyTop"], lt["skyHorizon"])
        for i, p in enumerate(prepped):
            sheet.paste(render_one(p, pal, sky), (LABEL_W + SKY_W + i * CELL, y))
        print(f"  {key}: {n}", flush=True)
    out = os.path.join(REPO, "assets", "kit", "previews", fname)
    sheet.save(out, optimize=True)
    print("wrote", os.path.relpath(out, REPO), sheet.size)


if __name__ == "__main__":
    keys = sys.argv[1:] or list(SHEETS)
    for k in keys:
        make(k)
