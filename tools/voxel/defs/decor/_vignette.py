"""Vignette: several decor pieces composed on a small meadow plot and rendered as one picture (not a kit asset)."""
import os

import numpy as np
from PIL import Image

from voxkit import kit, mesher, palette as palmod, render
from voxkit.grid import VoxelGrid


def piece(name):
    d, _, v = name.rpartition("_")
    mod = kit.load_def(d)
    params = dict(mod.META.get("variants", {}).get(v, {}), variant=v)
    meta = dict(mod.META)
    W, H, D = meta["size"](params, kit.CONFIG["tileVoxels"]) if callable(meta["size"]) else meta["size"]
    seed = kit._seed(name)
    import numpy as _np
    g = VoxelGrid(W, H, D, seed=seed)
    mod.build(g, kit.Ctx(name, params, kit.CONFIG["voxelSize"], kit.CONFIG["tileVoxels"], _np.random.default_rng(seed), seed))
    return g


def run(argv):
    pal_name = argv[0] if argv else "meadow"
    out = argv[1] if len(argv) > 1 else os.path.join(kit.KIT, "previews", "vignette_decor_v1.png")
    W, H, D = 104, 52, 76
    g = VoxelGrid(W, H, D, seed=7)
    g.chamfer_box(0, 0, 0, W, 6, D, "soil", corner=4)
    g.strata([(2, "rock.shade"), (4, "rock"), (6, "soil")], wobble=1)
    g.grass_cap("grass", depth=2, drip=2, drip_chance=0.5, light_chance=0.12, under=("soil", "rock", "rock.shade"))
    gy = 6
    # decals first (flat on the grass), then standing pieces back to front
    layout = [
        ("D_PaintSplat_A", 64, 18, gy - 1), ("D_PaintSplat_B", 20, 44, gy - 1),
        ("D_SteppingStones_C", 34, 4, gy - 1), ("D_SteppingStones_B", 54, 26, gy - 1),
        ("D_GardenArch_A", 2, 62, gy), ("D_MarketStall_B", 34, 60, gy), ("D_CloudStick_B", 66, 58, gy),
        ("D_BalloonCluster_A", 82, 56, gy), ("D_Well_A", 40, 34, gy), ("D_PicnicBlanket_A", 4, 32, gy),
        ("D_Easel_B", 60, 38, gy), ("D_StatueCreature_A", 86, 36, gy), ("D_Bench_B", 18, 56, gy),
        ("D_Flag_C", 0, 12, gy), ("D_FlowerPot_A", 28, 22, gy), ("D_PaintBucket_A", 54, 6, gy),
        ("D_PaintWagon_A", 78, 2, gy), ("D_LanternCrook_A", 28, 40, gy), ("D_Bunting_A", 36, 0, gy),
    ]
    for n, x, z, y in layout:
        g.paste(piece(n), x, y, z)
    pal = palmod.load(pal_name)
    res = mesher.mesh(g, pal.materials, kit.CONFIG["voxelSize"], closed=(), k=kit.CONFIG.get("texelsPerVoxel", 4), name="vignette")
    atl = mesher.bake(g, res, pal, ao=True)
    img = render.render(res, pal, atl, size=1500, ssaa=2, az=32, el=34, figure=True,
                        label=f"Decor vignette: {len(layout)} pieces on a meadow plot ({res.tris} tris)  [{pal_name}]")
    # crop to the content: anything that differs from the sky gradient
    arr = np.asarray(img).astype(int)
    yy = np.linspace(0, 1, arr.shape[0])[:, None, None]
    sky = (render.SKY_TOP * (1 - yy) + render.SKY_BOTTOM * yy) * 255
    diff = np.abs(arr - sky).sum(2) > 24
    diff[:70] = False  # label
    ys, xs = np.where(diff)
    pad = 30
    box = (max(0, xs.min() - pad), max(0, ys.min() - pad - 60), min(arr.shape[1], xs.max() + pad), min(arr.shape[0], ys.max() + pad))
    img = img.crop(box)
    img.save(out, optimize=True)
    print(out, res.tris)
