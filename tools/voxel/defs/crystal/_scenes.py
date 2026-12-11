"""Vignette scenes for the crystal and storm kits: a handful of pieces on a ground slab. Run via
`_runner.py vignette crystal|storm`. Output goes to assets/kit/previews/vignette_<set>_<n>.png."""
import os

import _sheets

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "assets", "kit", "previews")


def slab(role_a, role_b):
    def f(sc):
        W, H, D = sc.shape
        sc.box(0, 0, 0, W, 4, D, role_a)
        sc.box(0, 0, 0, W, 1, D, role_b)
        _sheets._GH[id(sc)] = 4
    return f


SCENES = {
    "crystal": [
        ("glass_grove", [("X_GlassTree_L_A", -10, -4, 0), ("X_GlassTree_M_B", 8, -8, 90), ("X_Crystal_M_A", 0, 6, 0),
                         ("X_CrystalFlower_A", -14, 8, 0), ("X_CrystalFlower_B", 12, 6, 0), ("X_CrystalBush_A", 14, -12, 0),
                         ("X_ShardFence_Run_A", -6, 18, 0), ("X_MirrorPool_A", 0, -16, 0)]),
        ("geode_hollows", [("X_GeodeCliff_A", -12, -14, 0), ("X_Geode_Split_B", 0, 4, 0), ("X_Crystal_L_A", 12, -8, 0),
                           ("X_PrismArch_A", -2, 18, 0), ("X_LightPillar_A", 16, 10, 0), ("X_MineCart_A", -14, 8, 0)]),
        ("frostbell", [("X_FrostbellChapel_A", 0, -4, 0), ("X_FrostPine_L_A", -16, -8, 0), ("X_FrostPine_M_A", 16, -4, 0),
                       ("X_FrostBell_A", 10, 12, 0), ("X_IceBoulder_A", -12, 10, 0), ("X_CrystalLamp_A", -6, 12, 0)]),
    ],
    "storm": [
        ("rod_fields", [("St_LightningRod_L_A", -12, -6, 0), ("St_LightningRod_M_A", 8, -10, 0), ("St_RodTower_A", 0, 8, 0),
                        ("St_BoltStone_A", 16, 6, 0), ("St_ChargedRock_B", -16, 10, 0), ("St_Puddle_A", 8, 16, 0),
                        ("St_LightningLane_A", -2, -18, 0)]),
        ("turbine_ridge", [("St_Turbine_A", -8, -4, 0), ("St_TurbineSmall_A", 12, -8, 0), ("St_WindSock_A", 10, 8, 0),
                           ("St_WeatherVane_A", -14, 10, 0), ("St_SlateSpire_A", 16, 12, 0), ("St_CloudTree_M_A", 0, 14, 0)]),
        ("downpour_docks", [("St_Dock_B", 0, 4, 0), ("St_RainOutpost_A", -4, -12, 0), ("St_AirshipHull_A", 14, -10, 0),
                            ("St_RainBarrel_C", 14, 12, 0), ("St_Anvil_B", -16, 10, 0), ("St_AirshipBalloon_A", -18, -2, 0)]),
    ],
}
GROUND = {"crystal": ("grass", "stone"), "storm": ("grass", "rock")}


def run(setname, names=()):
    for n, pl in SCENES[setname]:
        if names and n not in names:
            continue
        out = os.path.join(OUT, f"vignette_{setname}_{n}.png")
        a, b = GROUND[setname]
        try:
            t = _sheets.scene(setname, pl, ground=slab(a, b), out=out, title=f"{setname}: {n}")
            print(n, t, "tris ->", out)
        except Exception as e:
            print(n, "FAILED", repr(e))
