"""Contact sheets and vignette scenes for the crystal and storm sets (proof-sheet style, like contact_v1.png)."""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, TOOLS)
from voxkit import kit, mesher, palette as palmod, render  # noqa: E402
from voxkit.grid import VoxelGrid  # noqa: E402

TITLES = {"crystal": "Glassreach (crystal) kit: proof batch v1 (scale block = 2x5 stud player)",
          "storm": "Thunderhead (storm) kit: proof batch v1 (scale block = 2x5 stud player)"}
PAL = {"crystal": "crystal_a", "storm": "storm_a"}


def _defs(setname, names=()):
    """DefRefs of one island group (main's kit.list_defs walks the subfolders now)."""
    return [r for r in kit.list_defs() if r.group == setname and (not names or str(r) in names)]


def contact(setname, names=(), out=None, cols=5, cell=384):
    sets = ("crystal", "storm") if setname == "all" else (setname,)
    for s in sets:
        items = []
        for d in _defs(s, names):
            for asset, _ in kit.expand(d):
                p = os.path.join(kit.KIT, "previews", f"{asset}__{PAL[s]}.png")
                if not os.path.exists(p):
                    continue
                e = __import__("json").load(open(os.path.join(kit.KIT, "entries", f"{asset}.json")))
                fp = e["footprintStuds"]
                items.append((f"{asset}  {e['tris']}t  {fp[0]:g}x{fp[2]:g}x{fp[1]:g}", Image.open(p)))
        sheet = render.contact_sheet(items, cols=cols, cell=cell, title=TITLES[s])
        path = out or os.path.join(kit.KIT, "previews", f"contact_{s}_v1.png")
        sheet.save(path, optimize=True)
        print(f"{len(items)} previews -> {os.path.relpath(path, kit.REPO)} {sheet.size}")


def build_grid(def_name, asset, params, voxel=0.5):
    mod = kit.load_def(def_name)
    meta = dict(mod.META)
    W, H, D = meta["size"](params, 32) if callable(meta["size"]) else meta["size"]
    seed = kit._seed(asset) + int(params.get("seed", 0))
    g = VoxelGrid(W, H, D, seed=seed)
    mod.build(g, kit.Ctx(asset, params, voxel, 32, np.random.default_rng(seed), seed))
    return g


def scene(setname, placements, size_studs=(64, 40, 64), ground=None, out="scene.png", title="", px=1024,
          az=35.0, el=30.0):
    """placements: (asset_name, x_studs, z_studs, yaw_deg) with x, z measured from the scene centre. Pieces are built
    from their defs, pasted at stud offsets (yaw in 90 degree steps) onto an optional ground slab."""
    vox = 0.5
    W, H, D = (int(s / vox) for s in size_studs)
    sc = VoxelGrid(W, H, D, seed=3)
    if ground:
        ground(sc)
    index = {}
    for s in ("crystal", "storm"):
        for d in _defs(s):
            for asset, params in kit.expand(d):
                index[asset] = (d, params)
    for asset, x, z, yaw, *rest in placements:
        d, params = index[asset]
        g = build_grid(d, asset, params)
        data = g.data.copy()
        if asset.startswith('X_CrownFloor'):
            data = np.repeat(np.repeat(np.repeat(data, 2, 0), 2, 1), 2, 2)
        k = (int(yaw) // 90) % 4
        # rotate about Y: np.rot90 on the (x, z) axes
        data = np.rot90(data, k=k, axes=(0, 2)) if k else data
        og = VoxelGrid(*data.shape)
        og.roles = list(g.roles)
        og._role_ix = dict(g._role_ix)
        og.data = data
        ox = int(round(W / 2 + x / vox - data.shape[0] / 2))
        oz = int(round(D / 2 + z / vox - data.shape[2] / 2))
        oy = rest[0] if rest else int(ground_h(sc))
        sc.paste(og, ox, int(oy), oz)
    pal = palmod.load(PAL[setname])
    res = mesher.mesh(sc, pal.materials, vox, closed=(), k=4, name="scene")
    atl = mesher.bake(sc, res, pal, ao=True)
    img = render.render(res, pal, atl, size=px, az=az, el=el, figure=True, label=title)
    img.save(out, optimize=True)
    return res.tris


_GH = {}


def ground_h(sc):
    return _GH.get(id(sc), 0)


def vignettes(setname, names=()):
    import _scenes
    _scenes.run(setname, names)
