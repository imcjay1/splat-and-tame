"""Vignette scenes and category-split contact sheets for the crystal and storm kits. Run via
`_runner.py vignette crystal|storm` and `_runner.py sheets crystal|storm`. Outputs go to assets/kit/previews/."""
import os

import numpy as np
from PIL import Image

import _sheets
from voxkit import kit, noise, render

OUT = os.path.join(kit.REPO, "assets", "kit", "previews")


def meadow(top="grass", soil="soil", path="path", seed=7):
    """Meadow-style ground slab in the island palette: soil body that tapers underneath, a grass top with wrapped patches,
    a few tufts, and a winding path of flat stones. Rounded corners and a hanging-soil underside like the decor vignette."""
    def f(sc):
        W, H, D = sc.shape
        sc.chamfer_box(0, 2, 0, W, 6, D, soil, corner=6)
        sc.chamfer_box(3, 0, 3, W - 3, 2, D - 3, soil + ".shade", corner=8)
        sc.chamfer_box(0, 4, 0, W, 6, D, top, corner=6)
        topm = (sc.Y == 5) & sc.solid
        sc.patches(topm, top + ".light", scale=7, threshold=0.62)
        sc.patches(topm, top + ".shade", scale=9, threshold=0.68, seed=4)
        xs = np.arange(W)[:, None]
        zc = D * 0.72 + 6 * np.sin(xs / 9.0)
        band = np.abs(np.arange(D)[None, :] - zc) < 4.5
        band &= (xs > 4) & (xs < W - 4)
        for x in range(W):
            for z in range(D):
                if band[x, z] and (x + z) % 7 not in (0,) and sc.solid[x, 5, z]:
                    sc.set(x, 5, z, path)
        rng = np.random.default_rng(seed)
        for _ in range(60):
            x, z = int(rng.integers(6, W - 6)), int(rng.integers(6, D - 6))
            if sc.solid[x, 5, z] and not band[x, z]:
                sc.box(x, 6, z, x + 1, 6 + int(rng.integers(1, 3)), z + 1, top + ".light")
        _sheets._GH[id(sc)] = 6
    return f


SCENES = {
    "crystal": [
        ("glass_grove", [("X_GlassTree_L_A", -14, -8, 0), ("X_GlassTree_M_B", 12, -12, 0), ("X_GlassTree_M_C", -2, -16, 0),
                         ("X_Crystal_M_A", 6, 2, 0), ("X_CrystalFlower_A", -12, 4, 0), ("X_CrystalFlower_B", 16, 6, 0),
                         ("X_CrystalBush_C", -4, 4, 0), ("X_MirrorPool_A", -16, 16, 0), ("X_ShardFence_Run_A", 14, 20, 0),
                         ("X_StarSparkle_A", 2, 12, 0)]),
        ("geode_hollows", [("X_GeodeCliff_A", -14, -20, 0), ("X_GeodeCliff_C", 6, -20, 0), ("X_Geode_Split_B", -2, -4, 0),
                           ("X_Crystal_L_A", 18, -4, 0), ("X_PrismArch_A", -8, 14, 0), ("X_LightPillar_A", 20, 14, 0),
                           ("X_MineCart_A", 8, 12, 0), ("X_Crystal_S_B", -20, 0, 0)]),
        ("frostbell", [("X_FrostbellChapel_A", 0, -8, 0), ("X_FrostPine_L_A", -20, -10, 0), ("X_FrostPine_M_A", 20, -4, 0),
                       ("X_FrostBell_A", 12, 12, 0), ("X_IceBoulder_A", -14, 8, 0), ("X_CrystalLamp_A", -4, 8, 0),
                       ("X_SnowDrift_B", 2, 18, 0), ("X_Sledge_A", -20, 20, 0)]),
        ("crystal_heroes", [("X_Crystal_XL_A", -14, -4, 0), ("X_Crystal_L_B", 18, -8, 0), ("X_Crystal_S_C", 6, 12, 0),
                            ("X_Crystal_M_C", -12, 16, 0), ("X_IceSpire_L_A", 28, 10, 0), ("X_CrystalFlower_C", 0, 6, 0)]),
    ],
    "storm": [
        ("rod_fields", [("St_LightningRod_L_A", -16, -8, 0), ("St_LightningRod_M_A", 6, -12, 0), ("St_RodTower_A", 0, 4, 0),
                        ("St_BoltStone_A", 18, 2, 0), ("St_ChargedRock_B", -18, 10, 0), ("St_Puddle_A", 10, 14, 0),
                        ("St_CloudTree_M_A", -6, 16, 0), ("St_StormFlower_A", 22, 16, 0), ("St_TeslaCoil_A", 24, -12, 0)]),
        ("turbine_ridge", [("St_Turbine_A", -10, -6, 0), ("St_TurbineSmall_A", 14, -12, 0), ("St_KnifeRidge_A", 4, -20, 0),
                           ("St_WindSock_A", 16, 6, 0), ("St_WeatherVane_A", -20, 12, 0), ("St_SlateSpire_A", 22, 12, 0),
                           ("St_CloudTree_L_A", -2, 14, 0)]),
        ("downpour_docks", [("St_Dock_B", 0, 8, 0), ("St_RainOutpost_A", -8, -14, 0), ("St_AirshipHull_A", 18, -10, 0),
                            ("St_RainBarrel_C", 18, 12, 0), ("St_Anvil_B", -22, 12, 0), ("St_AirshipBalloon_A", -24, -2, 0),
                            ("St_AirshipProp_A", 28, 4, 0)]),
        ("ruins_and_forge", [("St_RuinTower_C", -14, -8, 0), ("St_AnvilForge_A", 14, -10, 0), ("St_CalmStones_A", 0, 12, 0),
                             ("St_HailMound_B", -18, 14, 0), ("St_CloudTree_M_B", 22, 10, 0), ("St_LightningLane_A", 10, 20, 0)]),
    ],
}
GROUND = {"crystal": dict(top="grass", soil="stone", path="path"), "storm": dict(top="grass", soil="soil", path="path")}


def run(setname, names=()):
    for n, pl in SCENES[setname]:
        if names and n not in names:
            continue
        out = os.path.join(OUT, f"vignette_{setname}_{n}_v2.png")
        try:
            t = _sheets.scene(setname, pl, size_studs=(84, 56, 68), ground=meadow(**GROUND[setname]), out=out,
                              title=f"{setname}: {n}")
            print(n, t, "tris ->", os.path.relpath(out, kit.REPO))
        except Exception as e:
            import traceback; traceback.print_exc()
            print(n, "FAILED", repr(e))


GROUPS = {
    "crystal": {
        "clusters": "Crystal_S Crystal_M Crystal_L Crystal_XL IceSpire_L CrystalBush CrystalFlower StarSparkle",
        "trees_rocks": "GlassTree_M GlassTree_L FrostPine_M FrostPine_L IceBoulder Geode_Split SnowDrift",
        "terrain": "GeodeCliff CavernArch CavernWall GlacierStep FrozenFall IcePlate MirrorPool GlintPool IcicleRow IceBridge_16",
        "structures_props": "PrismPillar PrismArch LightPillar ShardFence_Run ShardFence_Post FrostbellChapel FrostBell QuarryCrane MineCart CrystalLamp Sledge",
    },
    "storm": {
        "rods_machines": "LightningRod_M LightningRod_L RodTower TeslaCoil Turbine TurbineSmall WeatherVane WindSock",
        "rocks_terrain": "SlateSpire BoltStone ChargedRock HailMound KnifeRidge RuinTower SlateTerrace LightningLane CycloneRing CalmStones",
        "cloud_plants": "CloudShelf_16 CloudTree_M CloudTree_L CloudTerrace CloudWisp StormFlower MarshReeds Puddle StaticPool BounceVent",
        "airship_buildings": "Dock AirshipHull AirshipBalloon AirshipProp Anvil AnvilForge RainBarrel RainOutpost",
    },
}


def sheets(setname):
    pre = {"crystal": "X_", "storm": "St_"}[setname]
    for grp, names in GROUPS[setname].items():
        _sheets.contact(setname, [pre + n for n in names.split()],
                        out=os.path.join(OUT, f"contact_{setname}_{grp}_v2.png"), cols=6, cell=300)
