#!/usr/bin/env python3
"""Previews for the daily approval sheet.

  python3 tools/voxel/preview.py --stage assets/world/layouts/Meadow/Meadow_07.json   # overhead + entry-gate views
  python3 tools/voxel/preview.py --stage a.json b.json --out /tmp/sheet.png           # several stages on one sheet
  python3 tools/voxel/preview.py N_Tree_Puff_M nature --palette Meadow_C --out sheet.png   # piece contact sheet
Stage views use the stage's palette atlas; pieces not built yet draw as magenta boxes (listed under the image).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont


# Builds must not depend on Python's per-process string hashing (a def that used hash(str) once produced different
# textures on every run), so every kit tool re-executes itself with a fixed hash seed.
if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from voxkit import kit, layoutfmt, scene  # noqa: E402


def stage_images(path: str, size: int = 768):
    layout = layoutfmt.load(path)
    layout["pieces"] = layout["pieces"] + layout["landmarkPieces"]  # draw the landmark where the island puts it
    index = scene.piece_index()
    top, missing, fallback = scene.view_overhead(layout, index, size=size)
    f = layout["functional"]
    g = np.array(f["gateIn"]["p"], float)
    inward = -g / (np.linalg.norm(g) or 1)
    eye = g + inward * 6 + np.array([0, 5.5, 0])
    target = g + inward * 60 + np.array([0, 6, 0])
    gate, _, _ = scene.view_from(layout, index, eye, target, size=size)
    sid = layout["stageId"]
    scene.label(top, f"{sid}  overhead  ({layout['palette']})")
    scene.label(gate, f"{sid}  from the entry gate at 5.5 studs")
    return top, gate, missing, fallback


def stage(paths, out: str | None = None, size: int = 768) -> str:
    if isinstance(paths, str):
        paths = [paths]
    rows = []
    allmissing, allfb = set(), set()
    for p in paths:
        top, gate, missing, fallback = stage_images(p, size)
        allmissing |= set(missing)
        allfb |= set(fallback)
        rows.append((top, gate))
    gh = int(size * 9 / 16)
    W = size * 2
    foot = (22 if allmissing else 0) + (22 if allfb else 0)
    sheet = Image.new("RGB", (W, len(rows) * size + foot), (24, 22, 48))
    for i, (top, gate) in enumerate(rows):
        sheet.paste(top, (0, i * size))
        sheet.paste(gate, (size, i * size + (size - gh) // 2))
    if allmissing:
        d = ImageDraw.Draw(sheet)
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 13)
        except OSError:
            font = ImageFont.load_default()
        y = len(rows) * size + 4
        if allmissing:
            d.text((8, y), "magenta = not built yet: " + ", ".join(sorted(allmissing)), fill=(255, 190, 255), font=font)
            y += 22
        if allfb:
            d.text((8, y), "not baked for this palette (shown in their primary palette): " + ", ".join(sorted(allfb))[:300],
                   fill=(255, 230, 160), font=font)
    if out is None:
        base = os.path.splitext(paths[0])[0]
        out = base + ".preview.png"
    sheet.save(out, optimize=True)
    print(f"stage preview -> {os.path.relpath(out, kit.REPO) if out.startswith(kit.REPO) else out}")
    return out


def pieces(names, palette=None, out=None, title="Splat and Tame voxel kit"):
    """Contact sheet from the built previews (assets/kit/previews), in the given palette where one was built."""
    from voxkit import render
    ents = kit.all_entries()
    sel = [e for k, e in ents.items() if not names or e.get("group") in names or any(k.startswith(n) for n in names)]
    items = []
    for e in sel:
        p = palette if palette and f"preview:{palette}" in e["files"] else e["palettes"][0]
        f = e["files"].get(f"preview:{p}")
        if f and os.path.exists(os.path.join(kit.REPO, f)):
            items.append((f"{e['kitId']}  {e['tris']} tris  [{p}]", Image.open(os.path.join(kit.REPO, f))))
    sheet = render.contact_sheet(items, cols=4, title=title)
    out = out or os.path.join(kit.KIT, "previews", "contact.png")
    sheet.save(out, optimize=True)
    print(f"contact sheet ({len(items)} pieces) -> {out}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--stage", nargs="*", default=None)
    ap.add_argument("--palette", default=None)
    ap.add_argument("--out", default=None)
    ap.add_argument("--size", type=int, default=768)
    a = ap.parse_args()
    if a.stage:
        stage(a.stage, a.out, a.size)
    else:
        pieces(a.names, a.palette, a.out)


if __name__ == "__main__":
    main()
