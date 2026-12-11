"""Vignette: composes a Sugar Shelf stage corner from the kit meshes and renders it with the voxkit preview renderer
(one merged mesh, atlases stacked). Output: assets/kit/previews/vignette_candy_v1.png (and a close-up)."""
import copy
import math
import os
import sys
import time
from dataclasses import replace

import numpy as np
from PIL import Image

from voxkit import kit, mesher, palette as palmod, render
from voxkit.grid import VoxelGrid

HERE = os.path.dirname(os.path.abspath(__file__))
MAIN_DEFS = os.path.dirname(HERE)
_cache = {}
palette_for = {}


def mint_ground():
    """Candy_B Mint Garden ground (spec 2.3: GroundTop #A9F2DA, soil biscuit) for the vignette, so props do not vanish into
    pink: candy palette with grass swapped to mint. Built in memory; palettes/ is not touched."""
    base = palmod.load('candy')
    roles = {r: palmod.rgb_to_hex(base.rgb(r)) for r in base.roles() if not r.startswith('grass.')}
    roles['grass'] = '#A9F2DA'
    roles['flower_a'] = '#FFF1A8'
    roles['flower_b'] = '#FF9FCF'
    return palmod.Palette('candy_mint_ground', roles, base.materials, base.jitter)


palette_for['GrassTile'] = mint_ground()


def prep(def_name, asset, params=None, defs=HERE, closed_open=True):
    key = (def_name, asset)
    if key in _cache:
        return _cache[key]
    old = kit.DEFS
    kit.DEFS = defs
    try:
        mod = kit.load_def(def_name)
        meta = dict(mod.META)
        params = params if params is not None else dict(dict(kit.expand(def_name))[asset])
        W, H, D = meta["size"](params, kit.CONFIG["tileVoxels"]) if callable(meta["size"]) else meta["size"]
        seed = kit._seed(asset) + int(params.get("seed", 0))
        g = VoxelGrid(W, H, D, seed=seed)
        mod.build(g, kit.Ctx(asset, params, kit.CONFIG["voxelSize"], kit.CONFIG["tileVoxels"], np.random.default_rng(seed), seed))
    finally:
        kit.DEFS = old
    pal = palmod.load(palette_for.get(def_name, "candy")) if isinstance(palette_for.get(def_name, "candy"), str) else palette_for[def_name]
    res = mesher.mesh(g, pal.materials, kit.CONFIG["voxelSize"], closed=(), k=kit.CONFIG["texelsPerVoxel"], name=asset)
    atl = mesher.bake(g, res, pal, ao=True)
    _cache[key] = (res, atl)
    return res, atl


def rot_y(v, quarter):
    for _ in range(quarter % 4):
        v = np.stack([v[..., 2], v[..., 1], -v[..., 0]], -1)   # +90 degrees about Y
    return v


def compose(instances):
    """instances: (def, asset, x, y, z, quarter_turns [, defs_dir]) in studs -> (MeshResult, atlas)."""
    atlases, order = {}, []
    for inst in instances:
        d, a = inst[0], inst[1]
        defs = inst[6] if len(inst) > 6 else HERE
        res, atl = prep(d, a, defs=defs)
        if a not in atlases:
            atlases[a] = atl
            order.append(a)
    wmax = max(atlases[a].shape[1] for a in order)
    offs, y = {}, 0
    for a in order:
        offs[a] = y
        y += atlases[a].shape[0]
    big = np.zeros((y, wmax, 3), np.uint8)
    for a in order:
        im = atlases[a]
        big[offs[a]:offs[a] + im.shape[0], :im.shape[1]] = im
    parts = []
    bmin, bmax = np.full(3, 1e9), np.full(3, -1e9)
    for inst in instances:
        d, a, x, yy, z, q = inst[:6]
        defs = inst[6] if len(inst) > 6 else HERE
        res, atl = prep(d, a, defs=defs)
        h, w = atl.shape[:2]
        for p in res.parts:
            pos = rot_y(p.positions.astype(np.float64), q) + np.array([x, yy, z])
            nrm = rot_y(p.normals.astype(np.float64), q)
            uv = p.uvs.copy().astype(np.float64)
            uv[:, 0] = uv[:, 0] * w / wmax
            uv[:, 1] = (uv[:, 1] * h + offs[a]) / y
            parts.append(replace(p, positions=pos, normals=nrm, uvs=uv))
            bmin = np.minimum(bmin, pos.min(0))
            bmax = np.maximum(bmax, pos.max(0))
    out = mesher.MeshResult(parts=parts, k=4, atlas_size=(wmax, y), voxel=0.5, grid_shape=(0, 0, 0), bounds_min=bmin, bounds_max=bmax)
    return out, big


def scene():
    S = []
    add = lambda d, a, x, z, q=0, y=2.0, defs=HERE: S.append((d, a, x, y, z, q, defs))
    # ground: pink icing tiles from the generic GrassTile (re-skinned by the candy palette), a wafer road down the middle
    for i in range(-4, 4):
        for j in range(-3, 3):
            add("GrassTile", "GrassTile", i * 16 + 8, j * 16 + 8, 0, 0.0, MAIN_DEFS)
    for j in range(-3, 3):
        add("WaferTile", "C_WaferTile_A" if j % 2 == 0 else "WaferTile_C", 0, j * 16 + 8, 0, 0.0)
    # the arch over the road
    add("DonutArch", "C_DonutArch_A", 0, -30, 0)
    # back row
    add("SphinxStatue", "C_SphinxStatue_A", -42, 33, 0)
    add("TaffyMachine", "C_TaffyMachine_A", 28, 36, 0)
    add("RockCandy", "C_RockCandy_Base_A", -12, 40, 0)
    # left side: bazaar corner
    add("BonbonStall", "C_BonbonStall_A", -33, 2, 0)
    add("MacaronStool", "C_MacaronStool_Table_B", -22, -12, 0)
    add("MacaronStool", "C_MacaronStool_Stool_A", -29, -14, 0)
    add("MacaronStool", "C_MacaronStool_Stool_C", -16, -18, 0)
    add("CandyJar", "C_CandyJar_A", -44, -8, 0)
    add("CandyJar", "C_CandyJar_C", -50, -6, 0)
    add("Lollipop", "C_Lollipop_L_A", -57, -22, 0)
    add("Lollipop", "C_Lollipop_M_B", -46, -28, 0)
    add("Lollipop", "C_Lollipop_XL_A", -58, 18, 0)
    add("GumdropBush", "C_GumdropBush_M_A", -40, -38, 0)
    add("GumdropBush", "C_GumdropBush_L_C", -20, -42, 0)
    add("ChocolateRock", "C_ChocolateRock_M_A", -58, -42, 0)
    add("CookieStone", "C_CookieStone_A", -12, 4, 0, 1.0)
    add("CookieStone", "C_CookieStone_B", -17, 10, 0, 1.0)
    add("SprinkleScatter", "C_SprinkleScatter_B", -14, 20, 0, 1.0)
    # right side: cupcake house and garden
    add("CupcakeHouse", "C_CupcakeHouse_House_B", 46, 14, 0)
    add("CottonCandyTree", "C_CottonCandyTree_L_A", 56, -4, 0)
    add("CottonCandyTree", "C_CottonCandyTree_M_C", 30, -6, 0)
    add("CandyCane", "C_CandyCane_XL_A", 48, -42, 0)
    add("CandyCane", "C_CandyCane_L_B", 38, -36, 0)
    add("CandyCane", "C_CandyCane_Post_A", 12, -22, 0)
    add("LemonadeFountain", "C_LemonadeFountain_A", 22, -14, 0, 1.0) if False else None
    add("JellyCube", "C_JellyCube_L_A", 24, -28, 0)
    add("JellyCube", "C_JellyCube_M_C", 14, -36, 0)
    add("MarshmallowStack", "C_MarshmallowStack_A", 24, 6, 0)
    add("MarshmallowStack", "C_MarshmallowStack_B", 20, 20, 0)
    add("WaferBlock", "C_WaferBlock_B", 54, 38, 0)
    add("GumdropBush", "C_GumdropBush_S_B", 36, -16, 0)
    add("LicoriceReeds", "C_LicoriceReeds_A", 42, -20, 0)
    add("LicoriceReeds", "C_LicoriceReeds_C", 18, 32, 0)
    add("SprinkleScatter", "C_SprinkleScatter_A", 8, 24, 0, 1.0)
    for k, z in enumerate((-8, 8)):
        add("LicoriceFence", "C_LicoriceFence_Run_A", 10, z - 8, 1, 2.0) if False else None
    # fence line along the road's right edge, rotated to run along Z
    for k, z in enumerate((-12, 4, 20)):
        add("LicoriceFence", "C_LicoriceFence_Run_" + "ABC"[k % 3], 10.0, z + 8, 1)
    add("LicoriceFence", "C_LicoriceFence_Post_C", 10.0, 24.0, 1)
    return S


def main():
    t0 = time.perf_counter()
    S = scene()
    S = [s for s in S if s]
    res, atl = compose(S)
    print(f"vignette: {len(S)} instances, {res.tris} tris, composed in {time.perf_counter() - t0:.1f} s")
    pal = palmod.load("candy")
    out = os.path.join(kit.KIT, "previews")
    img = render.render(res, pal, atl, size=2600, ssaa=1, az=32, el=32, figure=False, label=None)
    # crop to the scene (anything that is not the sky gradient), then add a caption strip
    a_ = np.asarray(img).astype(int)
    yy = np.linspace(0, 1, a_.shape[0])[:, None, None]
    sky = (render.SKY_TOP * (1 - yy) + render.SKY_BOTTOM * yy) * 255
    diff = (np.abs(a_ - sky) > 10).any(-1)
    ys, xs = np.where(diff)
    pad = 40
    box = (max(0, xs.min() - pad), max(0, ys.min() - pad), min(a_.shape[1], xs.max() + pad), min(a_.shape[0], ys.max() + pad + 40))
    img = img.crop(box)
    from PIL import ImageDraw, ImageFont
    dr = ImageDraw.Draw(img)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
    dr.text((24, 18), f"Splat and Tame: Sugar Shelf kit vignette, a bazaar corner  ({len(S)} placed pieces, {res.tris} tris)", fill=(30, 40, 70), font=f)
    img.save(os.path.join(out, "vignette_candy_v1.png"), optimize=True)
    print("vignette written", img.size, round(time.perf_counter() - t0), "s")


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.dirname(HERE)))
    main()
