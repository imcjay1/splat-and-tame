"""Contact sheets, quick peeks and the vignette for the decor set."""
import json
import os
import sys

from PIL import Image

from voxkit import kit, render

KITDIR = kit.KIT


def entries():
    ed = os.path.join(KITDIR, "entries")
    out = []
    for fn in sorted(os.listdir(ed)):
        if fn.startswith("D_") and fn.endswith(".json"):
            out.append(json.load(open(os.path.join(ed, fn))))
    return out


def preview(name, pal):
    p = os.path.join(KITDIR, "previews", f"{name}__{pal}.png")
    return Image.open(p) if os.path.exists(p) else None


def run(cmd, argv):
    if cmd == "peek":  # peek <prefix> [palette] [cols]
        pre = argv[0]
        pal = argv[1] if len(argv) > 1 else "meadow"
        cols = int(argv[2]) if len(argv) > 2 else 3
        items = []
        for e in entries():
            if e["name"].startswith(pre):
                im = preview(e["name"], pal)
                if im:
                    items.append((f"{e['name']} {e['tris']}t", im))
        sheet = render.contact_sheet(items, cols=cols, cell=420)
        sheet.save("/tmp/peek.png")
        print("/tmp/peek.png", len(items))
    elif cmd == "sheets":
        sheets()
    elif cmd == "vignette":
        import _vignette
        _vignette.run(argv)


def sheets():
    es = entries()
    cell = 256
    cols = 8
    items = [(f"{e['name'][2:]}  {e['tris']}t", preview(e["name"], "meadow")) for e in es]
    items = [i for i in items if i[1] is not None]
    other = []
    seen = set()
    for k, e in enumerate(es):
        base = e["name"].rsplit("_", 1)[0]
        if base in seen:
            continue
        seen.add(base)
        pal = ("candy", "crystal", "storm")[len(seen) % 3 if len(seen) % 3 else 0]
        pal = ["candy", "crystal", "storm"][(len(seen) - 1) % 3]
        im = preview(e["name"], pal)
        if im:
            other.append((f"{e['name'][2:]}  [{pal}]", im))
    a = render.contact_sheet(items, cols=cols, cell=cell, title="Splat and Tame decor kit v1: Meadow, every variant (grey block = 2x5 stud player)")
    b = render.contact_sheet(other, cols=cols, cell=cell, title="Same meshes re-skinned: candy, crystal and storm palettes (variant A of each piece)")
    sheet = Image.new("RGB", (a.width, a.height + b.height), (24, 22, 48))
    sheet.paste(a, (0, 0))
    sheet.paste(b, (0, a.height))
    out = os.path.join(KITDIR, "previews", "contact_decor_v1.png")
    sheet.save(out, optimize=True)
    print(out, sheet.size)
