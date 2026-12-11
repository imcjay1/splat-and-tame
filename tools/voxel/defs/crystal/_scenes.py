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
        sc.patches(topm, top + ".light", scale=7, threshold=0.7)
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
        ("glass_grove", [("X_GlassTree_L_A", -14, -6, 0), ("X_GlassTree_M_B", 10, -10, 0), ("X_Crystal_M_A", 4, 4, 0),
                         ("X_CrystalFlower_A", -8, 8, 0), ("X_CrystalFlower_B", 16, 4, 0), ("X_CrystalBush_C", -2, 12, 0),
                         ("X_MirrorPool_A", -20, 14, 0), ("X_ShardFence_Run_A", 14, 16, 0)]),
        ("geode_hollows", [("X_GeodeCliff_A", -12, -18, 0), ("X_GeodeCliff_C", 8, -18, 0), ("X_Geode_Split_B", -4, -2, 0),
                           ("X_Crystal_L_A", 16, -2, 0), ("X_PrismArch_A", -8, 14, 0), ("X_LightPillar_A", 20, 14, 0),
                           ("X_MineCart_A", 6, 12, 0)]),
        ("frostbell", [("X_FrostbellChapel_A", 0, -8, 0), ("X_FrostPine_L_A", -20, -8, 0), ("X_FrostPine_M_A", 20, -4, 0),
                       ("X_FrostBell_A", 12, 12, 0), ("X_IceBoulder_A", -14, 10, 0), ("X_CrystalLamp_A", -4, 10, 0)]),
        ("crystal_heroes", [("X_Crystal_XL_A", -12, -6, 0), ("X_Crystal_L_B", 18, -8, 0), ("X_Crystal_S_C", 6, 12, 0),
                            ("X_Crystal_M_C", -16, 14, 0), ("X_CrystalFlower_C", 0, 6, 0)]),
    ],
    "storm": [
        ("rod_fields", [("St_LightningRod_L_A", -16, -6, 0), ("St_LightningRod_M_A", 4, -12, 0), ("St_RodTower_A", 0, 6, 0),
                        ("St_BoltStone_A", 18, 0, 0), ("St_ChargedRock_B", -18, 12, 0), ("St_Puddle_A", 10, 14, 0),
                        ("St_TeslaCoil_A", 24, -12, 0)]),
        ("turbine_ridge", [("St_KnifeRidge_A", 2, -18, 0), ("St_Turbine_A", -14, 6, 0), ("St_TurbineSmall_A", 12, 4, 0),
                           ("St_WindSock_A", 22, 14, 0), ("St_WeatherVane_A", -26, 18, 0), ("St_CloudTree_M_A", 4, 18, 0)]),
        ("downpour_docks", [("St_Dock_B", 0, 10, 0), ("St_RainOutpost_A", -12, -14, 0), ("St_AirshipHull_A", 14, -12, 0),
                            ("St_RainBarrel_C", 22, 10, 0), ("St_Anvil_B", -24, 12, 0), ("St_AirshipBalloon_A", -26, -2, 0)]),
        ("ruins_and_forge", [("St_RuinTower_C", -14, -8, 0), ("St_AnvilForge_A", 14, -10, 0), ("St_CalmStones_A", 0, 12, 0),
                             ("St_HailMound_B", -20, 14, 0), ("St_CloudTree_M_B", 22, 12, 0)]),
    ],
}
GROUND = {"crystal": dict(top="grass", soil="stone", path="path"), "storm": dict(top="grass", soil="soil", path="path")}


def _patch(asset, n=3, step=16, cy=0, extra=()):
    return [(asset, (i - (n - 1) / 2) * step, (j - (n - 1) / 2) * step, 0, 0) for i in range(n) for j in range(n)] + list(extra)


SCENES3 = {
    "crystal": [
        ("ground_ice", _patch("X_Ground_Ice_16_A") + [("X_Crystal_M_A", 0, 0, 0, 0)], None),
        ("ground_frost_lilac", [("X_Ground_Frost_32_A", -16, 0, 0, 0), ("X_Ground_Lilac_32_B", 16, 0, 0, 0),
                                ("X_Ground_Cracked_32_C", -16, 32, 0, 0), ("X_Ground_Ice_32_B", 16, 32, 0, 0)], None),
        ("heroes_a", [("X_FrozenFallWall_A", -18, -14, 0), ("X_CathedralSpire_A", 14, -10, 0), ("X_AuroraPylon_A", 0, 14, 0),
                      ("X_MirrorLakeRim_A", -22, 14, 0)], "meadow"),
        ("crown", [("X_CrownLeg_A", -22, -22, 0, 0), ("X_CrownLeg_B", 22, -22, 0, 0), ("X_CrownLeg_C", 0, 24, 0, 0), ("X_CrownFloor_A", 0, 0, 0, 88)], None),
    ],
    "storm": [
        ("ground_flags", _patch("St_Ground_Flags_16_A") + [("St_BoltStoneNF_A", 0, 0, 0, 0)], None),
        ("ground_wet_scorch", [("St_Ground_Wet_32_A", -16, 0, 0, 0), ("St_Ground_Scorch_32_B", 16, 0, 0, 0),
                               ("St_Ground_Flags_32_C", 0, 32, 0, 0)], None),
        ("cloud_floor", [("St_CloudFloor_32_A", -16, -16, 0, 0), ("St_CloudFloor_32_B", 16, -16, 0, 0),
                         ("St_CloudFloor_Edge_32_A", -16, -48, 0, 0), ("St_CloudFloor_Edge_32_B", 16, -48, 0, 0),
                         ("St_CloudTree_M_A", 0, -16, 0, 8), ("St_StormFlower_A", 10, -10, 0, 8)], None),
        ("cliffs", [("St_CliffWall_H16_A", -16, 14, 0, 0), ("St_CliffWall_H16_B", 16, 14, 0, 0),
                    ("St_CliffWall_H32_A", -16, -6, 0, 0), ("St_CliffWall_H48_A", 16, -6, 0, 0)], "meadow"),
        ("crash_site", [("St_CrashHull_A", -8, -8, 0), ("St_CrashEnvelope_A", 14, 8, 0), ("St_CrashDebris_A", -18, 12, 0)], "meadow"),
        ("heroes", [("St_RodArray_A", -16, -12, 0), ("St_Observatory_A", 18, -10, 0), ("St_TurbineFarm_A", 0, 14, 0)], "meadow"),
        ("mooring", [("St_MooringMast_A", -10, -8, 0), ("St_Gangway_A", 8, 0, 0), ("St_MooringCrates_A", 18, 10, 0),
                     ("St_OutpostHutStorm_A", -18, 12, 0), ("St_UpgradeStandStorm_A", 0, 14, 0)], "meadow"),
    ],
}

GROUPS3 = {
    "crystal": {
        "ground_tiles": " ".join(f"Ground_{k}_{s}" for s in (16, 32) for k in ("Ice", "Frost", "Lilac", "Cracked")),
        "heroes": "FrozenFallWall CathedralSpire GeodeWalkIn MirrorLakeRim AuroraPylon CrownFloor CrownLeg",
    },
    "storm": {
        "ground_tiles": " ".join(f"Ground_{k}_{s}" for s in (16, 32) for k in ("Flags", "Wet", "Scorch")),
        "cloud_floor": "CloudFloor_16 CloudFloor_32 CloudFloor_Edge_16 CloudFloor_Edge_32 CloudFloor_CornerOut_16 CloudFloor_CornerIn_16 CloudBridge_32 FogWall_32",
        "cliffs_neonfree": "CliffWall_H16 CliffWall_H32 CliffWall_H48 LightningLaneNF BoltStoneNF ChargedRockNF",
        "heroes": "RodArray Observatory CrashHull CrashEnvelope CrashDebris TurbineFarm",
        "outpost_mooring": "UpgradeStandStorm OutpostHutStorm MooringMast Gangway MooringCrates",
    },
}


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


def run(setname, names=()):
    todo = [(n, pl, g, "v2") for n, pl in SCENES[setname] for g in [None]] + [(n, pl, g, "v3") for n, pl, g in SCENES3[setname]]
    for n, pl, gr, ver in todo:
        if ver == "v2":
            pl = [(a, x, -z, yaw) for (a, x, z, yaw) in pl]
            ground = meadow(**GROUND[setname]); size = (72, 56, 56)
        else:
            pl = [(p[0], p[1], -p[2], p[3]) + tuple(p[4:]) for p in pl]
            ground = meadow(**GROUND[setname]) if gr == "meadow" else None
            size = (80, 60, 80) if n.startswith("ground") or n in ("crown", "cloud_floor") else (72, 60, 56)
        if names and n not in names:
            continue
        out = os.path.join(OUT, f"vignette_{setname}_{n}_{ver}.png")
        try:
            t = _sheets.scene(setname, pl, size_studs=size, ground=ground, out=out, title=f"{setname}: {n}")
            print(n, t, "tris ->", os.path.relpath(out, kit.REPO))
        except Exception as e:
            import traceback; traceback.print_exc()
            print(n, "FAILED", repr(e))


def sheets(setname):
    pre = {"crystal": "X_", "storm": "St_"}[setname]
    for grp, names in GROUPS[setname].items():
        _sheets.contact(setname, [pre + n for n in names.split()],
                        out=os.path.join(OUT, f"contact_{setname}_{grp}_v2.png"), cols=6, cell=300)
    for grp, names in GROUPS3[setname].items():
        _sheets.contact(setname, [pre + n for n in names.split()],
                        out=os.path.join(OUT, f"contact_{setname}_{grp}_v3.png"), cols=6, cell=300)
