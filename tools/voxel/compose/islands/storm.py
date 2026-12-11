"""Thunderhead (island 4, Storm): composer parameters, the 20 stage recipes and the massif recipe.

Run: python3 tools/voxel/compose/cli.py Storm [--stages Storm_07 ...] [--shell] [--review out.png]

Terrain ideas, one per stage (the set-piece is the hero in the entry cone; no hero is used on more than two stages):
  1 wet landing with a glider pad    2 slate terraces      3 puddle lake with stepping stones  4 scorched rod field
  5 wind channel between ridges      6 sunken rain garden  7 one walkable cloud floor          8 static marsh
  9 quarry pit with a bolt-stone rim 10 forge dais         11 docks, mooring and a gangway      12 turbine farm on flags
 13 lightning lanes                 14 cyclone bowl        15 cloud terraces up to the outpost  16 volt ruin tiers
 17 hail hills                      18 the eye (calm bowl) 19 knife ridge climb                 20 summit plaza
"""
from __future__ import annotations

from ..core import Stage, foot, EDGES, surface_y, yaw_for  # noqa: F401
from ..spec import bands  # noqa: F401


def quarters(nw, ne, sw, se):
    out = []
    for i in range(8):
        col = []
        for j in range(8):
            west, north = i < 4, j < 4
            col.append(float(nw if west and north else ne if north else sw if west else se))
        out.append(col)
    return out


PARAMS = {
    # massif tops climb toward the Anvil summit (125): every stage reads against a taller rock wall
    "massif_levels": {
        (1, 3): quarters(30, 30, 30, 30),
        (2, 3): quarters(60, 60, 60, 60),
        (1, 2): quarters(80, 80, 80, 80),
        (1, 1): quarters(100, 100, 100, 100),
    },
    "massif_palette": "Storm_Eb",
    "summit_cells": [(2, 2)],
    "entry_edge": "S",
    "landmark_palette": "storm_e",
}

CLIFFS = {
    4: ("T_Terrace_Edge_Straight", "T_Terrace_CornerOut", 4),
    8: ("T_Terrace8_Edge_Straight", "T_Terrace8_CornerOut", 8),
    12: ("T_Terrace12_Edge_Straight", "T_Terrace12_CornerOut", 8),
    16: ("St_CliffWall_H16", "T_Cliff_CornerOut_H16", 6),
    32: ("St_CliffWall_H32", "T_Cliff_CornerOut_H32", 8),
    48: ("St_CliffWall_H48", "T_Cliff_CornerOut_H48", 8),
}
BASE = {
    "ground_flat": ["St_Ground_Flags_16_A"],
    "ground_detail": ["St_Ground_Wet_16_A"],
    "ground_detail_frac": 0.12,
    "ground_32": ["St_Ground_Flags_32_A"],
    "variants": ["A"],
    "rim": ["T_Ground_Edge_Straight_A"],
    "cliffs": CLIFFS,
    "wall_heights": [48, 32, 16, 12, 8],
    "outpost": "St_OutpostHutStorm_A",
}
PARAMS["theme"] = BASE


def th(**kw):
    d = dict(BASE)
    d.update(kw)
    return d


WET = th(ground_flat=["St_Ground_Wet_16_A"], ground_32=["St_Ground_Wet_32_A"],
         ground_detail=["St_Ground_Flags_16_A"])
SCORCH = th(ground_flat=["St_Ground_Scorch_16_A"], ground_32=["St_Ground_Scorch_32_A"],
            ground_detail=["St_Ground_Flags_16_A"])
CLOUD = th(ground_flat=["St_CloudFloor_16_A"], ground_32=["St_CloudFloor_32_A"],
           ground_detail=["St_CloudFloor_16_C"], rim=["St_CloudFloor_Edge_16_A"],
           rim_corner="St_CloudFloor_CornerOut_16_A", rim_corner_in="St_CloudFloor_CornerIn_16_A")

ROCKS = ["N_Rock_M_A", "N_Rock_M_B", "N_Rock_M_C"]
ROCK_L = ["N_Rock_L_A", "N_Rock_L_B"]
BOULD = ["N_Boulder_XL_A", "N_Boulder_XL_B"]
DEAD = ["N_Tree_Dead_A", "N_Tree_Dead_B"]
CHARGED = ["St_ChargedRockNF_A", "St_ChargedRockNF_B", "St_ChargedRockNF_C"]
BOLT = ["St_BoltStoneNF_A", "St_BoltStoneNF_B", "St_BoltStoneNF_C"]
WISP = ["St_CloudWisp_A", "St_CloudWisp_B", "St_CloudWisp_C"]
MARSH = ["St_MarshReeds_A", "St_MarshReeds_B", "St_MarshReeds_C"]
FLOWER = ["St_StormFlower_A", "St_StormFlower_B", "St_StormFlower_C"]
SOCK = ["St_WindSock_A", "St_WindSock_B", "St_WindSock_C"]
VANE = ["St_WeatherVane_A", "St_WeatherVane_B", "St_WeatherVane_C"]
ROD_M = ["St_LightningRod_M_A", "St_LightningRod_M_B", "St_LightningRod_M_C"]
HAIL = ["St_HailMound_A", "St_HailMound_B", "St_HailMound_C"]
CALM = ["St_CalmStones_A", "St_CalmStones_B", "St_CalmStones_C"]
CTREE_M = ["St_CloudTree_M_A", "St_CloudTree_M_B", "St_CloudTree_M_C"]
CLOUD_M = ["K_Cloud_M_A", "K_Cloud_M_B", "K_Cloud_M_D"]
TURB = ["St_TurbineSmall_A", "St_TurbineSmall_B", "St_TurbineSmall_C"]
STAND = ["St_UpgradeStandStorm_A", "St_UpgradeStandStorm_B", "St_UpgradeStandStorm_C", "St_UpgradeStandStorm_A"]
LAMP = ["O_Lantern_Post_A", "O_Lantern_Post_B"]
STEPS = ["D_SteppingStones_A", "D_SteppingStones_B"]
LOW = ("N_Rock_S_A", "N_Bush_S_A", "St_CloudWisp_A", "St_ChargedRockNF_A")
FILL = ("N_Rock_M_A", "St_StormFlower_A", "N_Bush_M_A")


def walk(*pts):
    """Node route through grid points, x first then z, no repeats."""
    out = [pts[0]]
    for (x, z) in pts[1:]:
        cx, cz = out[-1]
        while cx != x:
            cx += 1 if x > cx else -1
            out.append((cx, cz))
        while cz != z:
            cz += 1 if z > cz else -1
            out.append((cx, cz))
    return out


def dress(s, items, force=False, occupy=True):
    for it in items:
        s.prop(it[0], it[1], it[2], it[3] if len(it) > 3 else None, solid=False, force=force, occupy=occupy)


def hero(s, kit, x, z, yaw=0, col="foot"):
    return s.prop(kit, x, z, yaw, role="setPiece", force=True, col=col)


def storm_outpost(s, hut, hyaw, stands, altar, ayaw=0, syaw=0):
    s.prop(s.theme["outpost"], hut[0], hut[1], hyaw, col="foot", force=True, role="outpost")
    st = []
    for n, (sx, sz) in enumerate(stands):
        pc = s.prop(STAND[n], sx, sz, syaw, col="foot", force=True, role="stand")
        st.append({"p": pc["p"], "yaw": pc["yaw"], "slot": n + 1})
    s.func["stands"] = st
    pc = s.prop(s.theme["egg_altar"], altar[0], altar[1], ayaw, col="foot", force=True, role="eggAltar")
    s.func["eggAltar"] = {"p": pc["p"], "yaw": pc["yaw"], "eggId": s.st.get("eggId")}


def line_path(s, pool=("St_StormFlower_A", "N_Rock_M_A", "St_ChargedRockNF_A", "St_CloudWisp_A"), stride=24, off=13):
    """Props alongside the path (the 8-stud corridor keeps the fill from reaching the strips next to it)."""
    paths = [p for p in s.pieces if p.get("class") == "path"]
    for n, p in enumerate(paths[::max(1, stride // 16)]):
        x, _y, z = p["p"]
        side = 1 if n % 2 else -1
        for sx, sz in ((side * off, 0), (0, side * off)):
            k = pool[(n + abs(sx)) % len(pool)]
            if s.free(x + sx, z + sz, 3, pad=1) and s.level_ok(x + sx, z + sz, 3):
                s.prop(k, x + sx, z + sz, None, solid=False)


def fill2(s, pool=("N_Rock_M_A", "St_StormFlower_A", "St_ChargedRockNF_A", "N_Rock_M_B"), target=0.10, budget=38000, max_add=40):
    """Like Stage.fill_open but walks every empty spot (not just the 300 emptiest, which sit on the path corridor)."""
    import numpy as np
    added = 0
    while added < max_add and s.stats()["tris"] < budget:
        frac, pts, d = s.open_fraction()
        if frac <= target:
            break
        ok = False
        for i in np.argsort(-d)[:1500]:
            if d[i] <= 12:
                break
            x, z = float(round(pts[i][0])), float(round(pts[i][1]))
            k = pool[int(s.rng.integers(len(pool)))]
            if foot(k)[1] > 3 and s.in_vista(x, z, 4):
                k = "St_CloudWisp_A"
            if s.level_ok(x, z, 3) and s.prop(k, x, z, None, solid=False, r=3):
                ok = True
                added += 1
                break
        if not ok:
            break
    return added


def finish(s, scat=(), fill=FILL, spawn=None, budget=37500, tufts=True):
    line_path(s)
    for pool, n, kw in scat:
        if kw.get("solid") is not False:
            kw.setdefault("col", "foot")
        s.scatter(list(pool), n, budget=budget, **kw)
    if tufts:
        s.scatter(["N_GrassTuft_C"], 5, spacing=1, budget=budget)
        s.scatter(WISP, 3, spacing=3, budget=budget)
    fill2(s, target=0.12, budget=budget + 1500)
    s.fill_open(list(fill), target=0.10, budget=budget + 1000, low=LOW)
    return s.finish(spawn)


def base(s, route, ie, oe, wp, vista, chest_at, variant="A", drop="parapet"):
    s.ground()
    s.borders(drop=drop)
    s.lay_path(route, variant, ie, oe)
    s.waypoint(*wp)
    s.keep.append((wp[0], wp[1], 16))
    for q in ("gateIn", "gateOut"):
        if s.func.get(q):
            s.keep.append((s.func[q]["p"][0], s.func[q]["p"][2], 18))
    e, along, width = vista[0], vista[1], max(40, vista[2]) if len(vista) > 2 else 40
    s.vista(e, along, 40)
    s.chest(*chest_at)


# ---------------------------------------------------------------------------------------------------------------------
def storm_01(spec):
    s = Stage(spec, "Storm_01", theme=WET)
    s.notes = ["Squall Landing: wet flags under a 60-stud massif wall; the Rod Tower beacon is the first thing you see from the landing.",
               "Glider pad and wind socks on the lawn, the first outpost on a raised bluff in the north-east."]
    s.raise_rect(4, 0, 7, 1, 4)
    s.steps(4, 2, (0, -1)); s.steps(5, 2, (0, -1))
    s.gate_arch("S")
    base(s, walk((3, 6), (3, 3), (0, 3)), "S", "W", (24, 36), ("S", -26, 32), (-48, -50, 90))
    s.stairs("W", 5) if False else None
    hero(s, "St_RodTower_A", -26, -22)
    s.prop("O_GliderPad_A", 34, 22, 0, force=True, col="foot")
    storm_outpost(s, (36, -48), 0, [(16, -34), (26, -34), (36, -34), (46, -34)], (52, -24), 270)
    dress(s, [(SOCK[0], -44, 30), (SOCK[1], 44, 4), (SOCK[2], -8, -42), (VANE[0], -4, 20), ("St_RainBarrel_A", 14, 48)])
    return finish(s, [(CHARGED, 3, {"spacing": 3}), (DEAD, 2, {"spacing": 5}), (ROCKS, 4, {"spacing": 3}), (["St_Puddle_A", "St_Puddle_B"], 4, {"solid": False})],
                  spawn=[{"p": [0, 0, 30], "size": [90, 12, 50]}, {"p": [-20, 0, -10], "size": [50, 12, 40]}])


def storm_02(spec):
    s = Stage(spec, "Storm_02")
    s.notes = ["Slate Steps: slate terraces climb to a spire crown; stairs between each tier."]
    s.raise_rect(0, 0, 7, 2, 4)
    s.raise_rect(2, 0, 6, 1, 8)
    s.steps(1, 3, (0, -1)); s.steps(5, 3, (0, -1)); s.steps(3, 2, (0, -1))
    base(s, walk((6, 3), (0, 3)), "E", "W", (40, 26), ("S", 20, 28), (-50, -48, 90))
    hero(s, "St_SlateSpire_A", -20, -30)
    for (x, z, k, y) in [(10, -36, "St_SlateTerrace_A", 0), (-44, -36, "St_SlateTerrace_B", 90), (30, -50, "St_SlateTerrace_C", 180)]:
        s.prop(k, x, z, y, col="foot", force=True, y=8)
    s.prop("St_SlateSpire_B", 40, -34, 0, col="foot", force=True, y=8)
    dress(s, [("N_Rock_Arch_A", -40, 34), ("D_Cairn_A", 20, 40), ("D_Cairn_B", -20, 30)], force=False)
    return finish(s, [(ROCKS, 4, {"spacing": 3, "region": (26, -4, 54, 30)}), (CHARGED, 3, {"spacing": 3}), (ROCKS, 5, {"spacing": 3}), (BOULD, 2, {"spacing": 4})])


def storm_03(spec):
    s = Stage(spec, "Storm_03", theme=WET)
    s.notes = ["Puddle Flats: a shallow lake with stepping stones; the Tesla-green rod stands on the island in the lake."]
    s.pool(1, 0, 3, 1)
    s.pool(5, 6, 6, 6)
    base(s, walk((6, 3), (3, 3), (3, 0)), "E", "N", (30, -24), ("S", -20, 28), (-50, 44, 0), drop="parapet")
    hero(s, "St_LightningRod_M_C", 46, -2, 0)
    for x, z in [(-40, -14), (-28, -8), (-16, -14), (-4, -20), (6, -30)]:
        s.prop(STEPS[(x + z) % 2], x, z, 0, solid=False, force=True, y=-1.5, occupy=False)
    dress(s, [("St_RainBarrel_A", 40, 40), ("St_RainBarrel_B", 46, 34), ("D_BirdBath_A", -2, 44), (DEAD[0], -48, 30)])
    return finish(s, [(MARSH, 6, {"solid": False}), (["St_Puddle_A", "St_Puddle_B"], 3, {"solid": False}), (ROCKS, 3, {"spacing": 3})])


def storm_04(spec):
    s = Stage(spec, "Storm_04", theme=SCORCH)
    s.notes = ["Rod Fields: scorched ground and a grid of yellow-tipped rods around the rod array."]
    base(s, walk((3, 6), (3, 0)), "S", "N", (-24, 38), ("E", 0, 32), (-50, -50, 90))
    hero(s, "St_RodArray_A", -30, -4)
    for gx in (16, 36):
        for gz in (-40, -16, 8, 32):
            s.prop(ROD_M[(gx + gz) % 3], gx, gz, 0, solid=False, force=False)
    return finish(s, [(CHARGED, 3, {"spacing": 3}), (BOLT, 2, {"spacing": 4}), (DEAD, 2, {"spacing": 5})])


def storm_05(spec):
    s = Stage(spec, "Storm_05")
    s.notes = ["Gust Gap: a wind channel between two raised ridges; bounce vents in the floor of the gap, the rain outpost on the west ridge."]
    s.raise_rect(0, 0, 1, 7, 8)
    s.raise_rect(6, 0, 7, 3, 4)
    s.steps(5, 2, (1, 0))
    base(s, walk((3, 6), (3, 0)), "S", "N", (22, 38), ("E", -20, 24), (50, -50, 0))
    hero(s, "St_RainOutpost_A", -26, -16, 90)
    storm_outpost(s, (-46, 24), 90, [(-48, 40), (-48, 50), (-34, 44), (-34, 54)], (-38, 12), 90)
    s.func["bouncePads"] = []
    for x, z in [(-16, -28), (16, -4)]:
        s.bounce_pad(x, z, (x, 14, z))
    dress(s, [(SOCK[0], 4, 20), (SOCK[1], -20, -4), ("D_Windchime_A", 20, -30)])
    return finish(s, [(DEAD, 2, {"spacing": 5}), (CHARGED, 3, {"spacing": 3}), (ROCKS, 4, {"spacing": 3})])


def storm_06(spec):
    s = Stage(spec, "Storm_06")
    s.notes = ["Rain Gardens: a sunken garden of storm flowers and rain barrels round a cloud tree."]
    s.raise_rect(2, 2, 5, 5, -4)
    s.steps(3, 1, (0, 1)) if False else None
    s.steps(3, 6, (0, -1)) if False else None
    base(s, walk((3, 6), (3, 3), (4, 3), (4, 0), (3, 0)), "S", "N", (-36, 36), ("W", -10, 30), (-50, -50, 90))
    hero(s, "St_CloudTree_L_A", -20, -22)
    for i, (x, z) in enumerate([(20, -30), (32, -30), (20, 24), (32, 24), (-30, 10), (-36, -2)]):
        s.prop(["D_Planter_A", "D_Planter_B"][i % 2], x, z, 90, solid=False)
    return finish(s, [(FLOWER, 7, {"solid": False}), (["St_RainBarrel_A", "St_RainBarrel_B"], 3, {"solid": False}), (LAMP, 5, {"solid": False}),
                      (CTREE_M, 3, {"spacing": 4})])


def storm_07(spec):
    s = Stage(spec, "Storm_07", theme=CLOUD)
    s.notes = ["Thundercloud Shelf: the whole floor is cloud, one walkable shelf; a sky rock and a cloud bridge span the gap to the east."]
    s.raise_rect(0, 5, 2, 7, 4)
    s.steps(1, 4, (0, 1)) if False else None
    base(s, walk((3, 6), (3, 3), (6, 3)), "S", "E", (-30, 36), ("N", 20, 30), (-48, -48, 90))
    hero(s, "K_SkyRock_M_A", -26, -22, 0)
    s.prop("St_CloudBridge_32_A", 30, -30, 0, force=True, col="foot")
    for k, x, z in [(CLOUD_M[0], -44, 4), (CLOUD_M[1], 44, 48), (CLOUD_M[2], -10, 46)]:
        s.prop(k, x, z, 0, solid=False, force=True)
    s.func["flockNest"] = {"p": [-30, 0, 10]}
    return finish(s, [(CTREE_M, 4, {"spacing": 4}), (WISP, 6, {"solid": False}), (["K_Cloud_S_A", "K_Cloud_S_C"], 4, {"solid": False}),
                      (CALM, 2, {"spacing": 4})], tufts=False)


def storm_08(spec):
    s = Stage(spec, "Storm_08", theme=WET)
    s.notes = ["Static Marsh: two glowing static pools and reed beds; a tall rod stands on the one dry hummock."]
    s.pool(1, 4, 3, 5)
    s.pool(5, 1, 6, 2)
    base(s, walk((0, 3), (6, 3)), "W", "E", (-30, -34), ("N", -20, 32), (50, 44, 270))
    hero(s, "St_LightningRod_L_A", 16, -26, 0)
    dress(s, [("St_StaticPool_A", -8, -34)])
    return finish(s, [(MARSH, 10, {"solid": False}), (STEPS, 4, {"solid": False}), (DEAD, 3, {"spacing": 5}), (ROCK_L, 2, {"spacing": 3})])


def storm_09(spec):
    s = Stage(spec, "Storm_09", theme=SCORCH)
    s.notes = ["Bolt Quarry: a stepped pit; the path runs along the rim, quarry rock and bolt stones around the pit, bounce pads out."]
    s.raise_rect(2, 4, 5, 6, -4)
    s.raise_rect(3, 5, 4, 6, -8)
    s.steps(3, 4, (0, -1)) if False else None
    base(s, walk((0, 3), (6, 3)), "W", "E", (-30, -30), ("N", 0, 30), (-50, -50, 90))
    hero(s, "St_SlateSpire_C", -4, -24)
    s.func["bouncePads"] = []
    s.bounce_pad(-44, 34, (-30, 18, 34))
    s.bounce_pad(44, -34, (30, 18, -34))
    dress(s, [("D_Crates_A", -50, -20), ("D_Barrels_A", 50, 30), ("D_Wheelbarrow_A", 10, -46)], force=False)
    return finish(s, [(BOLT, 3, {"spacing": 3}), (ROCK_L, 3, {"spacing": 3}), (BOULD, 2, {"spacing": 4}), (CHARGED, 3, {"spacing": 3})])


def storm_10(spec):
    s = Stage(spec, "Storm_10", theme=SCORCH)
    s.notes = ["Anvil Forge: a forge dais (+8) on the north side with stairs; the forge, anvils and glowing embers, the outpost below."]
    s.raise_rect(1, 0, 4, 2, 8)
    s.steps(2, 3, (0, -1)) if False else None
    s.steps(3, 3, (0, -1))
    base(s, walk((0, 3), (6, 3)), "W", "E", (-34, 34), ("S", 20, 30), (50, 48, 270))
    hero(s, "St_AnvilForge_A", -10, -22, 0)
    s.prop("St_Anvil_A", 16, -32, 0, col="foot", force=True)
    storm_outpost(s, (36, -30), 180, [(22, -48), (32, -48), (42, -48), (52, -48)], (-10, 34), 0)
    dress(s, [("D_Campfire_A", -34, 20), ("D_Barrels_A", 34, 20), ("D_Crates_B", -50, 30)])
    return finish(s, [(CHARGED, 3, {"spacing": 3}), (LAMP, 4, {"solid": False}), (ROCKS, 3, {"spacing": 3})])


def storm_11(spec):
    s = Stage(spec, "Storm_11", theme=WET)
    s.notes = ["Downpour Docks: a harbour pool with piers; mooring mast, crates and a gangway. The airship hangs over the water."]
    s.pool(1, 0, 5, 1)
    base(s, walk((0, 3), (3, 3), (3, 6)), "W", "S", (-30, 20), ("E", 0, 30), (-50, 48, 90))
    hero(s, "St_MooringMast_A", 8, -18)
    s.prop("St_Gangway_A", -24, -26, 0, force=True, col="foot")
    s.prop("St_Dock_A", 28, -28, 0, force=True, col="foot")
    s.prop("St_AirshipHull_A", -6, -46, 0, force=True, y=14, solid=False)
    s.prop("St_AirshipBalloon_A", -6, -46, 0, force=True, y=26.5, solid=False)
    dress(s, [("St_MooringCrates_A", -42, -22), ("St_MooringCrates_B", 40, -22), ("O_Barrel_A", 44, 8), ("O_Crate_A", -44, 12)])
    return finish(s, [(LAMP, 5, {"solid": False}), (["St_RainBarrel_A", "St_RainBarrel_C"], 3, {"solid": False}), (CHARGED, 2, {"spacing": 3})])


def storm_12(spec):
    s = Stage(spec, "Storm_12")
    s.notes = ["Wind Turbines: a turbine farm on open flags; small turbines in rows either side of the path."]
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -34), ("E", 0, 30), (-50, -50, 90))
    hero(s, "St_TurbineFarm_A", -28, -10, 0)
    for z in (-24, 16, 40):
        s.prop(TURB[z % 3], 28, z, 0, solid=False)
    s.prop("O_Windmill_A", 40, -34, 0, force=False, col="foot")
    return finish(s, [(TURB, 3, {"spacing": 4}), (SOCK, 4, {"spacing": 4}), (VANE, 2, {"spacing": 4}), (CHARGED, 3, {"spacing": 3})])


def storm_13(spec):
    s = Stage(spec, "Storm_13", theme=WET)
    s.notes = ["Lightning Lanes: three glowing lanes (Neon-free) cross the field east to west; rod arrays at their heads."]
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -36), ("E", 0, 30), (-50, 48, 90), variant="A")
    hero(s, "St_RodArray_B", -26, 6, 0)
    for z in (-40, 24, 40):
        for i in range(-3, 4):
            x = 16 * i
            if s.free(x, z, 7, pad=0, lim=60):
                s.add(["St_LightningLaneNF_A", "St_LightningLaneNF_B", "St_LightningLaneNF_C"][(i + z) % 3], x, s.h_at(x, z), z, 90, cls="detail")
    return finish(s, [(ROD_M, 3, {"spacing": 6, "solid": False}), (BOLT, 3, {"spacing": 3}), (CHARGED, 3, {"spacing": 3})])


def storm_14(spec):
    s = Stage(spec, "Storm_14")
    s.notes = ["Cyclone Ring: the arena is a shallow bowl; three cyclone rings turn round the tall rod at its centre-left."]
    s.raise_rect(2, 2, 5, 5, -4)
    s.steps(3, 0, (0, 1)) if False else None
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -36), ("E", 0, 30), (-50, 48, 90))
    hero(s, "St_LightningRod_L_B", -20, -12, 0)
    for x, z, k in [(-20, -12, "St_CycloneRing_A"), (-34, 28, "St_CycloneRing_B"), (24, 36, "St_CycloneRing_C")]:
        s.prop(k, x, z, 0, solid=False, force=True)
    return finish(s, [(HAIL, 4, {"solid": False}), (CALM, 2, {"spacing": 3}), (SOCK, 3, {"spacing": 4}), (VANE, 2, {"spacing": 4}), (CHARGED, 3, {"spacing": 3})])


def storm_15(spec):
    s = Stage(spec, "Storm_15", theme=CLOUD)
    s.notes = ["Nimbus Terraces: cloud terraces step up to the outpost on the highest shelf."]
    s.raise_rect(0, 5, 3, 7, 4)
    s.raise_rect(0, 6, 2, 7, 8)
    s.steps(1, 4, (0, 1)) if False else None
    base(s, walk((3, 0), (3, 3), (0, 3)), "N", "W", (22, -34), ("E", 0, 30), (50, 48, 90))
    hero(s, "St_CloudTree_L_B", -18, -14)
    storm_outpost(s, (-40, 52), 90, [(-8, 50), (2, 50), (12, 50), (22, 50)], (-26, 44), 90)
    return finish(s, [(CTREE_M, 2, {"spacing": 4}), (WISP, 4, {"solid": False}), (CLOUD_M, 2, {"solid": False})], tufts=False, budget=35500)


def storm_16(spec):
    s = Stage(spec, "Storm_16", theme=SCORCH)
    s.notes = ["Volt Ruins: ruined towers on flagged tiers, knife-ridge walls and arches."]
    s.raise_rect(0, 0, 3, 2, 4)
    s.steps(1, 3, (0, -1)) if False else None
    base(s, walk((6, 3), (3, 3), (3, 0)), "E", "N", (36, 20), ("S", 0, 30), (-50, 48, 0))
    hero(s, "St_RuinTower_C", -20, 20)
    for (x, z, k, y) in [(-30, -34, "St_RuinTower_A", 90), (30, -30, "St_RuinTower_B", 180), (-44, 4, "St_KnifeRidge_B", 90), (44, 32, "St_KnifeRidge_C", 90)]:
        s.prop(k, x, z, y, col="foot", force=False)
    for k, x, z, y in [("O_RuinArch_A", 14, -14, 0), ("O_RuinArch_B", -10, 42, 0)]:
        s.prop(k, x, z, y, solid=False)
    return finish(s, [(CHARGED, 3, {"spacing": 3}), (ROCK_L, 3, {"spacing": 3}), (DEAD, 2, {"spacing": 5})])


def storm_17(spec):
    s = Stage(spec, "Storm_17")
    s.notes = ["Hailstone Hills: rolling hill blocks (+4, +8) strewn with hail mounds; a sky rock in the lee."]
    s.raise_rect(0, 5, 2, 7, 4)
    s.raise_rect(5, 0, 7, 2, 8)
    s.raise_rect(5, 5, 7, 7, 4)
    s.steps(3, 6, (0, 0)) if False else None
    base(s, walk((3, 6), (3, 0)), "S", "N", (-30, 34), ("E", -10, 30), (-50, -50, 90))
    hero(s, "K_SkyRock_M_B", -20, -2)
    return finish(s, [(HAIL, 14, {"spacing": 2.5}), (CHARGED, 3, {"spacing": 3}), (BOULD, 2, {"spacing": 4}), (["K_Cloud_S_A", "K_Cloud_S_C"], 4, {"solid": False})])


def storm_18(spec):
    s = Stage(spec, "Storm_18")
    s.notes = ["Eye of the Storm: a calm sunken eye ringed with calm stones; the observatory stands over it, the sky clear above."]
    s.raise_rect(2, 2, 5, 5, -4)
    base(s, walk((3, 6), (3, 0)), "S", "N", (30, 36), ("E", -10, 30), (50, -50, 90))
    hero(s, "St_Observatory_A", -22, 20)
    for i, (x, z) in enumerate([(-30, -8), (-24, -26), (0, -34), (26, -26), (-6, 34)]):
        s.prop(CALM[i % 3], x, z, 90 * (i % 4), col="foot", force=False)
    return finish(s, [(CLOUD_M, 4, {"solid": False}), (CTREE_M, 3, {"spacing": 4}), (WISP, 8, {"solid": False}), (CHARGED, 2, {"spacing": 3})])


def storm_19(spec):
    s = Stage(spec, "Storm_19", theme=SCORCH)
    s.notes = ["Skyrender Ridge: a long ridge (+8/+12) of knife blades runs north-south; the path climbs round its toe."]
    s.raise_rect(5, 0, 7, 5, 8)
    s.raise_rect(6, 0, 7, 2, 12)
    s.steps(4, 4, (1, 0)) if False else None
    base(s, walk((3, 6), (3, 3), (0, 3)), "S", "W", (-30, 36), ("N", -20, 32), (-50, -50, 90))
    hero(s, "St_LightningRod_M_B", 22, 20)
    for (x, z, k, y) in [(36, -30, "St_KnifeRidge_A", 90), (44, 6, "St_KnifeRidge_B", 90), (22, -46, "St_KnifeRidge_C", 0)]:
        s.prop(k, x, z, y, col="foot", force=True, y=s.h_at(x, z))
    return finish(s, [(CHARGED, 3, {"spacing": 3}), (BOULD, 2, {"spacing": 4}), (ROCK_L, 3, {"spacing": 3}), (DEAD, 2, {"spacing": 5})])


def storm_20(spec):
    """Summit over cells (2,1) and (2,2): origin is the centre of (2,1); (2,2) is z = +64..+192."""
    import json
    import os
    from ..spec import REPO
    s = Stage(spec, "Storm_20")
    s.notes = ["Thunder Anvil: summit plaza under the anvil (the plinth here is a placeholder; Islands.Storm.Landmark is built from the assembly).",
               "Cell (2,2) holds the plaza: outpost, glider pad, Alpha spot."]
    s.outer = set()
    for i in range(0, 8, 2):
        for j in range(0, 16, 2):
            s.add(["St_Ground_Flags_32_A", "St_Ground_Flags_32_B"][(i + j) % 2], -48 + 16 * i, -4, -48 + 16 * j, 90 * ((i + j) % 4), cls="ground")
    s.slab([0, -2, 64], [128, 4, 256], "ground", "floor, both cells")
    s.add("L_ThunderAnvil_Plinth", 0, 0, 0, 0, cls="landmark", role="setPiece", landmarkAssembly=True)
    s.gate_arch("E")
    s.func["gateIn"] = {"p": [60, 0, 0], "yaw": 90}
    s.prop("O_GliderPad_A", 44, 168, 270, force=True, col="foot")
    s.func["gliderPad"] = {"p": [44, 0, 168], "yaw": 270}
    storm_outpost(s, (-40, 160), 90, [(-48, 104), (-48, 116), (-48, 128), (-48, 140)], (-24, 160), 90, 90)
    s.chest(0, 18, 180)
    s.waypoint(44, 128)
    s.func["alphaSpot"] = {"p": [0, 0, 128], "ring": 18}
    s.func["flockNest"] = {"p": [-40, 0, 64]}
    s.func["summit"] = {"badge": "SummitStorm", "p": [0, 0, 128]}
    s.func["vista"] = {"edge": "S", "c": [0, 0, 180], "size": [40, 3, 24], "maxHeight": 3}
    s.func["gateOut"] = None
    path = [(48, 0), (48, 16), (48, 32), (48, 48), (48, 64), (48, 80), (32, 80), (16, 80), (0, 80), (0, 96)]
    for n, (x, z) in enumerate(path):
        s.add("T_Path_Straight_A", x, 0, z, 0 if n % 2 == 0 and (x, z) in path[:6] else 90, cls="path")
        s.rects.append((x - 8, z - 8, x + 8, z + 8))
    s.keep += [(0, 0, 36), (0, 30, 14)]
    for k, x, z in (("D_Flag_A", -12, 112), ("D_Flag_A", 12, 112), ("D_Flag_A", -12, 144), ("D_Flag_A", 12, 144)):
        s.prop(k, x, z, 0, solid=False, force=True)
    for k, x, z in ((ROD_M[0], 52, 100), (ROD_M[1], 52, 140), (ROD_M[2], -52, 80), (CHARGED[0], 30, 150), (CHARGED[1], -30, 176)):
        s.prop(k, x, z, 0, solid=False, force=True)
    s.scatter(ROCKS + ROCK_L, 8, region=(-52, -52, 52, 52), spacing=3, col="foot")
    s.scatter(WISP + CHARGED, 6, region=(-52, -52, 52, 52), spacing=3, solid=False)
    line_path(s)
    fill2(s, target=0.12, budget=38500)
    s.func["spawnZones"] = [{"p": [40, 0, -34], "size": [28, 12, 28]}, {"p": [40, 0, 40], "size": [28, 12, 28]}, {"p": [0, 0, 110], "size": [60, 12, 40]}]
    s.floor_slabs = lambda: None  # one floor slab for both cells above
    s.finish(s.func["spawnZones"])
    return s


def massif(s: Stage):
    """Massif cell: 2 x 2 masses (64 studs) at the quarter levels, cliffs up to higher neighbours, dead trees and slate."""
    th_ = s.theme
    L = s.levels
    for qi in (0, 1):
        for qj in (0, 1):
            top = L[qi * 4][qj * 4]
            hb = th_["massif_border"]["high"]
            k = th_["massif_mass"]["high"][(qi + 2 * qj + s.cell[0]) % 2]
            s.add(k, -32 + 64 * qi, top - hb - s.floor, -32 + 64 * qj, 90 * ((qi * 3 + qj + s.cell[1]) % 4), solid=True, cls="massif")
    for e in "NSWE":
        s.wall(e)
    pool = ["N_Tree_Dead_A", "N_Tree_Dead_B", "St_SlateSpire_A", "St_SlateSpire_C", "N_Rock_L_A"]
    n = 0
    for _ in range(80):
        if n >= 9:
            break
        x, z = [round(float(v)) for v in s.rng.uniform(-50, 50, 2)]
        qi, qj = int(x > 0), int(z > 0)
        if abs(x) < 6 or abs(z) < 6 or abs(x) > 54 or abs(z) > 54:
            continue
        if any(abs(x - ox) < 9 and abs(z - oz) < 9 for ox, oz, _r in s.occ):
            continue
        mass = next(p for p in s.pieces if p.get("class") == "massif" and (p["p"][0] > 0) == (x > 0) and (p["p"][2] > 0) == (z > 0))
        y = surface_y(mass, x, z)
        if y is None:
            continue
        s.add(pool[n % len(pool)], x, y, z, 90 * (n % 4), cls="L")
        s.occ.append((x, z, 5))
        n += 1
