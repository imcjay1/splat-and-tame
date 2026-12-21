"""Puffmeadow (island 1): composer parameters, the 20 stage recipes and the massif recipe.

Run: python3 tools/voxel/compose/cli.py Meadow [--stages Meadow_01 ...] [--shell] [--review]
"""
from __future__ import annotations

from .. import exterior
from ..core import Stage, foot, EDGES, surface_y  # noqa: F401
from ..spec import bands  # noqa: F401


def quarters(nw, ne, sw, se):
    """8 x 8 level map from four 64-stud quarter levels (massif cells are built from 64-stud masses)."""
    out = []
    for i in range(8):
        col = []
        for j in range(8):
            west, north = i < 4, j < 4
            col.append(float(nw if west and north else ne if north else sw if west else se))
        out.append(col)
    return out


PARAMS = {
    # massif border-top levels per 64-stud quarter (NW, NE, SW, SE): low next to the outer ring, stepping 16 at a
    # time toward the summit (125), so the summit and the Great Puff Tree stay the peak from every stage
    "massif_levels": {
        (1, 3): quarters(24, 24, 24, 24),
        (2, 3): quarters(40, 40, 40, 40),
        (1, 2): quarters(56, 56, 56, 56),
        (1, 1): quarters(72, 72, 72, 72),
    },
    "massif_palette": "Meadow_A",  # the whole shell (massif, bluffs, underside) in one skin
    "summit_cells": [(2, 2)],
    "entry_edge": "S",
    # rock1 exterior (13 Dec 2026): rim cliffs, turf lips, lobes, core dome and extras. The committed stage files have
    # drifted from these recipes, so the stages are not re-composed: islands/meadow_ext.py splices the exterior into
    # them (rim tiles to plain tiles, old walls to rock walls) and rebuilds _island.json. Run that, not cli.py Meadow.
    "theme": {"exterior": exterior.preset(
        "meadow",
        # (pass 3) two pinnacles, four stalactite clusters, four dressings, four fragments, a hang every 4th lip: pays for
        # the stepped hub-facing rim and the cove (Shell.Rim + Underside may not rise)
        n_pinnacles=2, n_fragments=4, n_stalactites=4, n_under_hang=4, rim_hang_every=4,
        # fragments stay out of the Puff Bridge (lands at island (368, 640) from the south) and the glide lane from
        # the summit glider pad (364, 360) toward Sugar Shelf (east, slightly north; leaves the rim near z 264)
        keepout=[(368, 660, 36), (368, 720, 36), (368, 790, 40),
                 (440, 335, 34), (520, 305, 36), (600, 280, 38), (680, 252, 40), (740, 232, 40)])},
    "landmark_palette": "meadow_e",
    # (13 Dec, exterior) the core dome hangs from here: -14 (was the default -30) shortens the rim lobes under the
    # high east and south cells (floors 50 to 75), whose cliff + lobe faces read as one flat 170-stud band from the
    # hub and the glide lane; every floor is 0 or higher, so the core still sits under the 4-stud ground tiles
    "core_top": -14.0,
}

PUFF_M = ["N_Tree_Puff_M_A", "N_Tree_Puff_M_B", "N_Tree_Puff_M_C"]
DAISIES = ["N_Flower_Daisy_A", "N_Flower_Daisy_C", "N_Flower_Bell_C"]
PATCHES = ["N_Flowers_Patch_A", "N_Flowers_Patch_B", "N_Flowers_Patch_C"]


def trees(s: Stage, kits, spots, col="trunk"):
    for n, (x, z) in enumerate(spots):
        s.prop(kits[n % len(kits)], x, z, col=col)


def dress(s: Stage, items, force=True, occupy=True):
    for it in items:
        s.prop(it[0], it[1], it[2], it[3] if len(it) > 3 else None, solid=False, force=force, occupy=occupy)


def finish(s: Stage, groves=None, patches=PATCHES, n_patches=3, small=DAISIES, n_small=10, tufts=6,
           fill=("N_Bush_L_A", "N_Rock_M_A", "N_Bush_S_B"), spawn=None, budget=37500):
    if groves:
        s.groves(groves[0] + 3, groves[1], groves[2], budget=budget - 4000)
    if patches:
        s.scatter(list(patches), n_patches, spacing=6, budget=budget)
    s.scatter(list(small), n_small, spacing=2, budget=budget)
    s.scatter(["N_GrassTuft_C"], tufts, spacing=1, budget=budget)
    s.fill_open(list(fill), target=0.10, budget=budget + 1000)
    return s.finish(spawn)


# ---------------------------------------------------------------------------------------------------------------------
def footbridge_slabs(s, x, z, deck, axis, ln=16, walk=12):
    """bridges4 (13 Dec 2026): one flat deck slab and a rail box each side for a D_FootBridge (12 walkable, 16 long)
    whose deck top is `deck`; functional.bridges feeds validate_layout bridge-deck."""
    if axis == "z":
        s.slab([x, deck - 1, z], [walk, 2, ln], "ground", "footbridge deck (bridges4)")
        for sx in (-1, 1):
            s.slab([x + sx * (walk / 2 + 0.75), deck + 2.5, z], [1.5, 5, ln], "prop", "footbridge rail (bridges4)")
        fr, to = [x, deck, z - ln / 2], [x, deck, z + ln / 2]
    else:
        s.slab([x, deck - 1, z], [ln, 2, walk], "ground", "footbridge deck (bridges4)")
        for sz in (-1, 1):
            s.slab([x, deck + 2.5, z + sz * (walk / 2 + 0.75)], [ln, 5, 1.5], "prop", "footbridge rail (bridges4)")
        fr, to = [x - ln / 2, deck, z], [x + ln / 2, deck, z]
    s.func.setdefault("bridges", []).append({"from": fr, "to": to, "width": walk, "kit": "D_FootBridge"})


def meadow_01(spec):
    s = Stage(spec, "Meadow_01")
    s.notes = ["Burrow Green: the Puff Bridge lands on the south rim at x = +48. Massif Falls (a double fall) pours off the massif "
               "into Burrow Pool straight ahead; Kite Hill's 75-stud cliff frames the east, with burrow caves at its foot.",
               "Two burrow mounds (+4) with steps; welcome arch at the bridge."]
    s.raise_rect(0, 1, 1, 2)
    s.raise_rect(6, 1, 7, 2)
    s.steps(0, 3, (0, -1)); s.steps(7, 3, (0, -1))
    s.pool(2, 0, 3, 1)
    s.ground()
    s.wall("W", 5, gate=True)
    s.stairs("W", 5)
    s.wall("N", waterfall_at=-16)
    s.wall("E", 75)
    s.falls(-16, 40, -60, 180, 48, wide=True, cls="XL", first_role="setPiece", note="Massif Falls into Burrow Pool")
    s.keep.append((-16, -48, 18))
    # bridges4: the Puff Bridge mouth is 16 studs (x 40 to 56); G_WelcomeArch_A left 8, G_GateArch_Meadow leaves 16
    s.add("G_GateArch_Meadow", 48, 0, 60, 0, solid=True, cls="gate", role="gateIn")
    s.keep.append((48, 58, 14))
    s.lay_path([(6, 6), (6, 5), (6, 4), (5, 4), (4, 4), (3, 4), (2, 4), (1, 4), (0, 4), (0, 3)], "A", "S", "W")
    s.waypoint(28, 44)
    s.vista("S", along=-24, width=40)
    s.chest(-40, -54, 90)
    for p in list(s.pieces):  # burrow caves at the foot of the east cliff
        if p["kit"].startswith("T_Cliff_Straight_H24") and p["p"][1] <= 0 and p["p"][0] > 50 and p["p"][2] in (-24, 24):
            p["kit"] = "T_Cliff_CaveMouth_H16_A"
            p["p"][1] = 0
            p["p"][0] = 61
    s.prop("N_Tree_Puff_L_A", -44, -40, col="trunk", force=True)
    s.prop("N_Tree_Puff_L_C", 44, -40, col="trunk", force=True)
    s.prop("N_Tree_Puff_L_B", -40, 36, col="trunk")
    trees(s, PUFF_M, [(-18, 42), (18, 30), (-52, 4), (36, -14), (-8, -24), (12, 46), (-30, 18)])
    dress(s, [("N_Reeds_A", -34, -36), ("N_Reeds_A", 10, -38), ("N_LilyPad_Cluster_A", -16, -40),
              ("N_LilyPad_Cluster_A", -2, -36), ("N_Rock_M_A", -35, -46), ("N_Rock_M_A", 11, -48)], occupy=False)
    dress(s, [("N_Rock_S_A", 52, -30), ("N_Rock_S_A", 54, 18), ("N_Bush_M_A", 52, 30), ("N_Bush_M_A", 52, -18)])
    s.prop("D_Signpost_A", 16, 58, 0, col="trunk", force=True)
    s.func["gateIn"] = {"p": [48, 0, 60], "yaw": 0}
    s.func["bridgeLanding"] = {"p": [48, 0, 64], "note": "the Puff Bridge (Hub/hub.json) meets the rim here"}
    return finish(s, groves=(5, ["N_Tree_Puff_M_A", "N_Tree_Puff_S_A"], ["N_Bush_M_A", "N_Bush_L_A", "N_Bush_S_B"]),
                  spawn=[{"p": [8, 0, 2], "size": [88, 12, 64]}, {"p": [-30, 0, 44], "size": [40, 12, 24]}])


def meadow_02(spec):
    s = Stage(spec, "Meadow_02")
    s.notes = ["Clover Steps: three clover beds climbing toward the massif (lawn, +4, +8), stone steps between them,",
               "a clover-ringed tree on each bed and the Clover Tree on the top step."]
    s.raise_rect(0, 0, 7, 2, 4)
    s.raise_rect(1, 0, 6, 1, 8)
    s.steps(2, 3, (0, -1)); s.steps(5, 3, (0, -1)); s.steps(3, 2, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(6, 3), (5, 3), (4, 3), (3, 3), (2, 3), (1, 3), (0, 3)], "A", "E", "W")
    s.prop("N_Tree_Puff_L_A", -24, -46, role="setPiece", col="trunk", force=True)
    s.waypoint(40, 24)
    s.vista("S", along=8, width=40)
    s.chest(48, -50, 180)
    trees(s, ["N_Tree_Puff_M_C", "N_Tree_Fruit_M_A", "N_Tree_Puff_S_C"], [(24, -46), (-48, -24), (40, -28), (-52, 34), (30, 44), (-10, 46)])
    dress(s, [("N_Clover_Patch_A", -2, -44), ("N_Clover_Patch_B", 10, -30), ("N_Clover_Patch_C", -40, -38),
              ("N_Clover_Patch_A", 14, 30), ("N_Clover_Patch_B", 44, 40), ("N_Clover_Patch_C", -34, 26)], force=False)
    dress(s, [("D_Pinwheel_A", 32, -36, 180), ("D_Pinwheel_B", -6, -32, 180), ("D_Bench_A", -28, 22, 180),
              ("D_FlowerPot_B", 52, -24, 180), ("D_BirdBath_A", -40, 48, 0), ("D_Bunting_A", 0, -50, 0)], force=False)
    for x, z, y in ((-44, -52, 8), (-10, -52, 8), (16, -52, 8), (44, -36, 4), (-56, -36, 4), (0, -24, 4)):
        s.prop(["D_Planter_A", "N_Flower_Cluster_A", "N_Bush_L_A"][(x + z) % 3], x, z, 0, solid=False, y=y)
    return finish(s, groves=(7, ["N_Tree_Puff_M_C", "N_Tree_Puff_S_C", "N_Tree_Fruit_M_A"], ["N_Bush_M_C", "N_Clover_Patch_A", "N_Bush_S_A"]),
                  n_patches=6)


def meadow_03(spec):
    s = Stage(spec, "Meadow_03")
    s.notes = ["Mushroom Hollow: giant 25 to 27-stud mushrooms over a shaded hollow, toadstool rings, small mushrooms.",
               "BouncePads: two pads at the foot of the big mushroom launch onto its cap (walkable slab), where the chest waits."]
    s.ground()
    s.borders()
    s.lay_path([(6, 3), (5, 3), (4, 3), (3, 3), (3, 2), (3, 1), (3, 0)], "A", "E", "N")
    s.prop("N_Mushroom_XL_A", -26, -6, 0, role="setPiece", force=True, col=[{"c": [0, 6, 0], "s": [5, 12, 5]}])
    s.slab([-26, 25.5, -6], [16, 1, 16], "ground", "mushroom cap top (walkable)")
    s.prop("N_Mushroom_XL_C", -40, 32, 90, force=True, col=[{"c": [0, 6, 0], "s": [5, 12, 5]}])
    s.prop("N_Mushroom_XL_B", 30, -36, 180, force=True, col=[{"c": [0, 6, 0], "s": [5, 12, 5]}])
    s.chest(-26, -4, 90, y=26)
    # (12 Dec) aimed ballistically: the old 92-stud/s launch topped out 21 studs up, 5 short of the cap
    s.bounce_pad(-12, 12, (-26, 26, -6), apex=6)
    s.bounce_pad(-46, 8, (-26, 26, -6), apex=6)
    s.waypoint(44, 22)
    s.vista("W", along=-30, width=36)
    dress(s, [("N_Mushroom_L_A", 18, 22), ("N_Mushroom_L_C", -10, -42), ("N_Mushroom_L_B", 42, -10),
              ("N_Mushroom_L_A", -50, -44), ("N_Mushroom_L_C", 16, 46), ("N_Toadstool_Ring_A", 22, -12),
              ("N_Toadstool_Ring_B", -30, 46)], force=False)
    s.scatter(["N_Mushroom_S_A", "N_Mushroom_S_B", "N_Mushroom_S_C"], 14, spacing=2, solid=False)
    return finish(s, groves=(6, ["N_Mushroom_L_A", "N_Tree_Puff_S_A"], ["N_Mushroom_S_A", "N_Mushroom_S_C", "N_Bush_M_A"]),
                  small=["N_Flower_Bell_C", "N_Flower_Daisy_A"], fill=("N_Mushroom_S_A", "N_Bush_M_A", "N_Rock_M_A"))


def meadow_04(spec):
    s = Stage(spec, "Meadow_04")
    s.notes = ["Pebble Brook: Pebble Falls pours from Pebble Rock, a rock floating over the +8 meadow terrace (the set-piece); the brook",
               "runs along the terrace, spills over a waterfall lip into Pebble Pool, and leaves under a footbridge to fall off the west rim."]
    s.raise_rect(4, 0, 7, 2, 8)
    s.stream([(7, 1), (6, 1), (5, 1), (4, 1)])
    s.pool(1, 1, 3, 2)
    s.stream([(0, 2)])
    s.steps(5, 3, (0, -1))
    s.ground()
    s.borders()
    # the lip replaces the terrace edge facing west at tile (4, 1)
    s.pieces = [p for p in s.pieces if not (p.get("terrace") and p["p"][2] == -40 and abs(p["p"][0] - 4) < 1)]
    s.add(s.theme["waterfall_lip"][8], 4, 0, -40, 90, solid=True, cls="border", note="the brook spills into Pebble Pool")
    s.add("K_SkyRock_M_A", 44, 36, -40, 90, cls="XL", role="setPiece", note="Pebble Rock: a floating rock the brook pours from")
    s.falls(44, 38, -40, 0, 30, cls="border", note="Pebble Falls, from the floating rock onto the terrace")
    for c in [(3, 6), (3, 5), (3, 4), (3, 3)]:
        x, z = s.node_xz(c)
        s.add("T_Path_Straight_B", x, 0, z, 0, cls="path")
        s.rects.append((x - 8, z - 8, x + 8, z + 8))
    # bridges4: the footbridge runs along X now, 12 walkable, deck flush with the -2 floor, one flat deck slab
    s.add("D_FootBridge_A", -56, -4, -24, 0, cls="detail", note="over the brook outlet")
    footbridge_slabs(s, -56, -24, -2, "x")
    s.add("T_Waterfall_8x32_A", -66, -30, -24, 90, cls="border", note="the brook spilling off the west rim")
    s.waypoint(24, 40)
    s.vista("W", along=36, width=32)
    s.chest(52, -56, 270, y=8)
    dress(s, [("D_SteppingStones_A", -24, -24), ("N_Pebbles_A", -10, -12), ("N_Pebbles_B", -30, -36),
              ("N_Reeds_A", -46, -12), ("N_Reeds_A", -10, -40)], occupy=False)
    trees(s, ["N_Tree_Willow_A", "N_Tree_Willow_C"], [(-50, -52), (-48, 8), (12, -6)])
    trees(s, ["N_Tree_Birch_A", "N_Tree_Birch_B"], [(-40, 40), (30, 22), (-24, 50), (44, 46), (20, -56)])
    return finish(s, groves=(7, ["N_Tree_Birch_A", "N_Tree_Puff_S_A"], ["N_Bush_M_A", "N_Rock_M_A"]), patches=PATCHES[:2],
                  spawn=[{"p": [0, 0, 28], "size": [96, 12, 56]}, {"p": [32, 8, -40], "size": [48, 12, 28]}])


def meadow_05(spec):
    s = Stage(spec, "Meadow_05")
    s.notes = ["Windmill Rise: the windmill turns on an +8 hill in the entry cone (O_Windmill_Sails_A spins about its hub).",
               "Outpost: hut, four upgrade stands and the WindmillPod egg altar on the west lawn by the rim."]
    s.raise_rect(1, 1, 3, 3, 8)
    s.steps(2, 4, (0, -1)); s.steps(4, 2, (-1, 0))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (4, 6), (4, 5), (4, 4), (4, 3), (4, 2), (4, 1), (3, 1), (3, 0)], "A", "S", "N")
    s.add("O_Windmill_A", -24, 8, -24, 180, cls="XL", role="setPiece")
    s.add("O_Windmill_Sails_A", -24, 20, -16, 180, cls="detail", note="spins about local Z; hub at local (0, 10, 0)")
    s.slab([-24, 18.5, -24], [11, 21, 11], "prop", "windmill")
    s.occ.append((-24, -24, 10))
    # stands 16 apart (12 Dec): the server buys from any stand in reach, 12 apart let you buy the neighbour's upgrade
    s.outpost((-40, 40), 90, [(-52, 4), (-52, 20), (-36, 52), (-20, 52)], altar_xz=(-24, 34), altar_yaw=90, stand_yaw=90)
    s.waypoint(22, 40)
    s.vista("W", along=-46, width=32)
    s.chest(-34, -40, 90, y=8)
    trees(s, ["N_Tree_Fruit_M_A", "N_Tree_Puff_M_B"], [(40, -44), (44, 12), (-50, -52), (24, -22)])
    dress(s, [("N_HayBale_A", 32, -8), ("N_HayBale_A", 40, 26), ("D_Wheelbarrow_A", -8, -48)])
    s.scatter(["N_Sunflower_A", "N_Sunflower_B"], 6, spacing=3, solid=False)
    return finish(s, groves=(4, ["N_Tree_Fruit_M_A", "N_Tree_Puff_S_A"], ["N_Bush_M_A", "N_HayBale_A"]),
                  spawn=[{"p": [20, 0, -14], "size": [56, 12, 72]}, {"p": [-30, 0, -10], "size": [40, 12, 20]}])


def meadow_06(spec):
    s = Stage(spec, "Meadow_06")
    s.notes = ["Sunflower Rows: farm rows of 13 to 19-stud sunflowers, fenced; the path threads between the rows.",
               "Set-piece: the Sunflower Lookout (O_KiteTower_B) beyond the rows (placeholder until the giant sunflower lands)."]
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (2, 5), (1, 5), (1, 4), (1, 3), (1, 2), (2, 2), (3, 2), (3, 1), (3, 0)], "A", "S", "N")
    s.prop("O_KiteTower_B", 22, -30, 180, role="setPiece", force=True, col="foot")
    s.waypoint(-46, 48)
    s.vista("W", along=10, width=32)
    s.chest(48, 4, 270)
    flowers = ["N_Sunflower_A", "N_Sunflower_B", "N_Sunflower_C"]
    n = 0
    for z in (-12, 4, 20, 36):
        for x in range(14, 54, 7):
            s.prop(flowers[(n * 5 + x) % 3], x, z, solid=False)
            n += 1
    for z in (-50, -36):
        for x in range(-50, 0, 7):
            s.prop(flowers[(n * 5 + x) % 3], x, z, solid=False)
            n += 1
    s.fence_run(10, 46, 58, 46)
    s.prop("D_Scarecrow_A", 32, 12, 180, col="trunk", force=True)
    s.prop("D_Scarecrow_B", -24, -44, 0, col="trunk", force=True)
    trees(s, ["N_Tree_Puff_M_B"], [(-44, 40), (-44, -6), (-26, 24)])
    s.prop("D_Wheelbarrow_B", -14, 40, 90, solid=False)
    return finish(s, groves=(3, ["N_Tree_Puff_M_B", "N_Tree_Puff_S_A"], ["N_Sunflower_A", "N_Sunflower_B", "N_Bush_M_A"]),
                  small=["N_Flower_Daisy_C", "N_Flower_Tulip_B"], fill=("N_HayBale_A", "N_Bush_M_A", "N_Sunflower_A"))


def meadow_07(spec):
    s = Stage(spec, "Meadow_07")
    s.notes = ["Beehive Orchard: rows of fruit trees, hives on stands, and the Hive Tree (a big puff tree with the two beehive trees).",
               "FlockNest at the Hive Tree."]
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (4, 3), (5, 3), (6, 3)], "B", "S", "E")
    s.prop("N_Tree_Puff_L_B", -14, -28, 0, role="setPiece", force=True, col="trunk")
    s.prop("O_BeehiveTree_A", -34, -36, 90, force=True, col="trunk")
    s.prop("O_BeehiveTree_B", 6, -40, 270, force=True, col="trunk")
    s.func["flockNest"] = {"p": [-14, 0, -12]}
    s.waypoint(-22, 42)
    s.vista("N", along=32, width=36)
    s.chest(-52, -52, 90)
    trees(s, ["N_Tree_Fruit_M_A", "N_Tree_Fruit_M_B", "N_Tree_Fruit_M_C"],
          [(-46, 20), (-30, 40), (-46, 40), (-30, 20), (24, 24), (40, 44), (40, 24), (24, 44), (38, -24), (38, -44)])
    dress(s, [("D_Beehive_A", -2, -20), ("D_Beehive_C", -30, -16), ("D_Beehive_A", 22, -18), ("D_Beehive_C", 52, -6),
              ("D_Crates_B", -50, 2, 90), ("D_Wheelbarrow_A", 20, 6, 0)], force=False)
    return finish(s, groves=(3, ["N_Tree_Fruit_M_A", "N_Tree_Fruit_M_B"], ["N_Bush_M_B", "N_Flower_Cluster_A"]),
                  fill=("N_Bush_M_B", "N_Rock_M_A", "N_Bush_S_B"))


def meadow_08(spec):
    import numpy as np
    s = Stage(spec, "Meadow_08")
    s.notes = ["Bramble Maze: a spanning-tree hedge maze on the path-node grid that always keeps the path route open; dead ends hold",
               "berry brambles and the chest; the maze-centre pine is the set-piece. Hedge collision: one prop slab per hedge wall."]
    s.ground()
    s.borders()
    route = [(0, 3), (1, 3), (2, 3), (2, 2), (3, 2), (4, 2), (4, 3), (5, 3), (6, 3)]
    s.lay_path(route, "B", "W", "E")
    s.prop("N_Tree_Pine_L_B", 0, 0, 0, role="setPiece", force=True, col="trunk")
    s.waypoint(-44, 28)
    s.vista("N", along=36, width=32)
    rng = np.random.default_rng(808)
    N = 7
    open_e = {frozenset((a, b)) for a, b in zip(route, route[1:])}
    seen = set(route)
    stack = list(route)
    rng.shuffle(stack)
    while stack:
        c = stack[-1]
        nb = [(c[0] + d[0], c[1] + d[1]) for d in ((1, 0), (-1, 0), (0, 1), (0, -1))]
        nb = [q for q in nb if 0 <= q[0] < N and 0 <= q[1] < N and q not in seen]
        if not nb:
            stack.pop()
            continue
        q = nb[int(rng.integers(len(nb)))]
        open_e.add(frozenset((c, q)))
        seen.add(q)
        stack.append(q)
    for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        open_e.add(frozenset(((3, 3), (3 + d[0], 3 + d[1]))))
    deg = {}
    for e in open_e:
        for c in e:
            deg[c] = deg.get(c, 0) + 1
    hedges = ["N_Hedge_Wall_8_A", "N_Hedge_Wall_8_B", "N_Hedge_Wall_8_C"]
    n = 0
    for i in range(N):
        for j in range(N):
            for d in ((1, 0), (0, 1)):
                q = (i + d[0], j + d[1])
                if q[0] >= N or q[1] >= N or frozenset(((i, j), q)) in open_e:
                    continue
                x, z = s.node_xz((i, j))
                mx, mz = x + d[0] * 8, z + d[1] * 8
                if s.in_vista(mx, mz, 6) or (abs(mx + 44) < 14 and abs(mz - 28) < 14):
                    continue
                for off in (-4, 4):
                    hx, hz = (mx, mz + off) if d[0] else (mx + off, mz)
                    s.add(hedges[n % 3], hx, 0, hz, 90 if d[0] else 0, cls="M", note="maze hedge")
                    s.occ.append((hx, hz, 3))
                    n += 1
                s.slab([mx, 2.5, mz], [2, 5, 16] if d[0] else [16, 5, 2], "prop", "maze hedge")
    leaves = sorted([c for c, k in deg.items() if k == 1 and c not in route], key=lambda c: -abs(c[0] - 3) - abs(c[1] - 3))
    cx, cz = s.node_xz(leaves[0])
    s.chest(cx, cz, 0)
    for c in leaves[1:6]:
        x, z = s.node_xz(c)
        if not s.in_vista(x, z, 5):
            s.prop(["N_Bramble_Berry_A", "N_Bramble_Berry_C"][int((x + z) % 2)], x, z, 0, solid=False, force=True)
    dress(s, [("D_GardenArch_A", -48, 0, 90), ("D_GardenArch_B", 48, 0, 90), ("D_Topiary_A", -10, -10, 0),
              ("D_Topiary_B", 10, 10, 0), ("D_Bench_B", -44, 44, 0)])
    return finish(s, n_patches=2, n_small=8, tufts=4, fill=("N_Bush_S_B",))


def meadow_09(spec):
    s = Stage(spec, "Meadow_09")
    s.notes = ["Lily Pond: a pond of lilies and reeds under the summit cliff, fed by Summit Falls (a double fall, 85 studs) through",
               "a stream-end pool tile; a sky jetty on the north rim; the chest is on stepping stones in the pond."]
    s.pool(3, 4, 6, 7)
    s.ground()
    s.borders(waterfall=("S", 52))
    s.lay_path([(0, 3), (0, 2), (1, 2), (2, 2), (3, 2), (4, 2), (5, 2), (6, 2), (6, 3)], "B", "W", "E")
    s.falls(52, 85, 60, 0, 85, wide=True, cls="XL", first_role="setPiece", note="Summit Falls")
    s.waypoint(-36, 24)
    s.vista("N", along=-24, width=36)
    s.chest(14, 30, 0, y=0)
    dress(s, [("N_LilyPad_Cluster_A", 2, 14), ("N_LilyPad_Cluster_B", 28, 22), ("N_LilyPad_Cluster_A", 36, 40),
              ("N_LilyPad_Cluster_B", -2, 40), ("N_Reeds_A", -14, 50), ("N_Reeds_A", 52, 4), ("N_Reeds_A", 24, 4),
              ("N_Cattail_Cluster_B", -12, 4), ("N_Cattail_Cluster_B", -14, 30), ("D_SteppingStones_B", 14, 30)], occupy=False)
    s.prop("D_SkyJetty_A", 30, -58, 0, solid=False, force=True)
    trees(s, ["N_Tree_Willow_A", "N_Tree_Willow_B"], [(-50, -50), (-30, 46), (-46, 46), (-24, -36), (8, -40), (40, -40), (-50, 0)])
    return finish(s, groves=(3, ["N_Tree_Willow_A", "N_Tree_Willow_B"], ["N_Reeds_A", "N_Bush_M_A"]),
                  fill=("N_Bush_M_A", "N_Rock_M_A"),
                  spawn=[{"p": [0, 0, -30], "size": [96, 12, 40]}, {"p": [-36, 0, 30], "size": [36, 12, 52]}])


def meadow_10(spec):
    s = Stage(spec, "Meadow_10")
    s.notes = ["Old Oak Glade: the milestone glade under a 58-stud oak; the path bends round its roots.",
               "Outpost (hut, stands, OrchardPod altar) on the south lawn; Alpha spot in the open east glade."]
    s.ground()
    s.borders()
    s.lay_path([(0, 3), (0, 4), (1, 4), (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (6, 3)], "B", "W", "E")
    s.prop("N_Tree_Oak_XL_A", 8, -20, 0, role="setPiece", force=True, col=[{"c": [0, 7, 0], "s": [8, 14, 8]}])
    s.outpost((-42, 44), 90, [(-30, 52), (-14, 52), (2, 52), (18, 52)], altar_xz=(28, 50), altar_yaw=180, stand_yaw=180)
    s.func["alphaSpot"] = {"p": [40, 0, -30], "ring": 16}
    s.keep.append((40, -30, 12))
    s.waypoint(-42, 22)
    s.vista("N", along=-36, width=32)
    s.chest(54, -54, 270)
    dress(s, [("N_Log_A", -22, -36, 90), ("N_Log_C", 32, 2, 0), ("N_Stump_A", -14, -6), ("N_Leaves_Scatter_A", -6, -12),
              ("N_Leaves_Scatter_B", 22, -30), ("N_Toadstool_Ring_C", -26, -16)], force=False)
    trees(s, ["N_Tree_Puff_M_A", "N_Tree_Birch_A", "N_Tree_Puff_M_C"], [(-50, -24), (52, -52), (52, 40), (-28, 28), (36, 30)])
    return finish(s, groves=(4, ["N_Tree_Birch_A", "N_Tree_Puff_M_C"], ["N_Bush_M_A", "N_Bush_L_A", "N_Stump_A"]),
                  spawn=[{"p": [-10, 0, -20], "size": [88, 12, 56]}, {"p": [36, 0, 30], "size": [40, 12, 24]}])


def meadow_11(spec):
    s = Stage(spec, "Meadow_11")
    s.notes = ["Fern Dell: a dell sunk 8 studs, ringed by pines, with fox dens in hollow logs, a rock arch over the dell floor,",
               "a fern carpet and fallen leaves; steps down from the path. Set-piece: the Dell Pine on the far lip, in the entry cone."]
    s.raise_rect(3, 1, 6, 3, -8)
    s.steps(3, 2, (-1, 0))
    s.ground()
    s.borders()
    s.lay_path([(0, 3), (1, 3), (2, 3), (2, 4), (3, 4), (3, 5), (3, 6)], "B", "W", "S")
    s.prop("N_Tree_Pine_L_A", 50, -50, 0, role="setPiece", force=True, col="trunk")
    s.waypoint(-40, 22)
    s.vista("N", along=-36, width=32)
    s.chest(26, -34, 0)
    for k, x, z, yaw in (("N_Rock_Arch_A", 32, -24, 0), ("N_Log_B", 14, -44, 90), ("N_Log_A", 44, -6, 0),
                         ("N_Stump_B", 20, -6, 0), ("D_Tent_A", 42, -40, 270)):
        s.prop(k, x, z, yaw, solid=False, force=True, y=-8)
    for x, z in ((6, -38), (22, -18), (38, -46), (48, -22), (12, -24), (30, -52), (54, -40), (4, -10)):
        s.prop("N_Fern_A", x, z, None, solid=False, force=True, y=-8, occupy=False)
    for k, x, z in (("N_Mushroom_S_A", 18, -30), ("N_Mushroom_S_B", 40, -30), ("N_Mushroom_L_A", 52, -10), ("N_Stump_A", 8, -50),
                    ("N_Log_C", -30, 20), ("N_Mushroom_S_A", -44, 30), ("N_Stump_B", 40, 40)):
        s.prop(k, x, z, None, solid=False, y=-8 if z < -2 and x > -2 else 0)
    s.prop("N_Leaves_Scatter_C", 30, -12, 0, solid=False, force=True, y=-8, occupy=False)
    trees(s, ["N_Tree_Pine_M_A", "N_Tree_Pine_M_B", "N_Tree_Birch_C"], [(-50, -50), (-24, -44), (-46, -14), (52, 30), (24, 44), (-30, 46), (-6, -52)])
    return finish(s, groves=(4, ["N_Tree_Pine_M_A", "N_Tree_Pine_S_A", "N_Tree_Birch_C"], ["N_Fern_A", "N_Bush_M_C", "N_Stump_B"]),
                  small=["N_Flower_Bell_C"], n_small=10, n_patches=2, fill=("N_Bush_M_C", "N_Rock_M_A", "N_Bush_S_B"),
                  spawn=[{"p": [-20, 0, 30], "size": [80, 12, 40]}, {"p": [32, -8, -24], "size": [56, 12, 40]}])


def meadow_12(spec):
    s = Stage(spec, "Meadow_12")
    s.notes = ["Hay Bale Farm: the red barn and the farm pump windmill, a fenced hay field, bales, barrels and a scarecrow.",
               "FlockNest on the hay stack. Set-piece: the farm windmill (O_Windmill_B) with the barn beside it."]
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (4, 1), (4, 2), (4, 3), (4, 4), (3, 4), (3, 5), (3, 6)], "A", "N", "S")
    s.add("O_Windmill_B", -24, 0, 34, 0, cls="XL", role="setPiece")
    s.add("O_Windmill_Sails_A", -24, 12, 26, 0, cls="detail", note="spins about local Z")
    s.slab([-24, 13, 34], [11, 26, 11], "prop", "windmill")
    s.occ.append((-24, 34, 9))
    s.prop("O_Barn_A", -30, 2, 90, force=True, col="foot")
    s.fence_run(14, -36, 54, -36, solid_slab=True)
    s.fence_run(14, -36, 14, 4, gaps=(2,))
    bales = ["N_HayBale_A", "N_HayBale_B", "N_HayBale_C"]
    n = 0
    for x in range(22, 54, 9):
        for z in range(-28, 2, 9):
            s.prop(bales[n % 3], x, z, (n % 2) * 90, solid=False)
            n += 1
    s.func["flockNest"] = {"p": [-46, 0, -40]}
    dress(s, [("N_HayBale_C", -46, -40, 0), ("N_HayBale_B", -42, -46, 90), ("O_Barrel_A", -12, 14), ("O_Barrel_B", -10, 20),
              ("D_Scarecrow_C", 36, -14, 270), ("D_Wheelbarrow_C", -4, -46, 0), ("D_Crates_C", 26, 30)], force=False)
    s.waypoint(-24, -48)
    s.vista("E", along=36, width=32)
    s.chest(-52, 52, 90)
    trees(s, ["N_Tree_Fruit_M_B", "N_Tree_Puff_M_A"], [(-50, -20), (44, 30), (50, 50), (24, 50)])
    return finish(s, groves=(3, ["N_Tree_Fruit_M_B", "N_Tree_Puff_M_A"], ["N_HayBale_A", "N_Bush_M_A"]),
                  fill=("N_HayBale_A", "N_Bush_M_A", "N_Rock_M_A"))


def meadow_13(spec):
    s = Stage(spec, "Meadow_13")
    s.notes = ["Blossom Hills: two blossom hills (+8 with a +12 crown on the west) with steps, pink blossom trees, a swing,",
               "a picnic and petal weather. Set-piece: the big blossom tree crowning the west hill."]
    s.raise_rect(0, 1, 2, 5, 8)
    s.raise_rect(1, 2, 2, 4, 12)
    s.raise_rect(5, 4, 6, 5, 8)
    s.steps(0, 6, (0, -1)); s.steps(1, 5, (0, -1)); s.steps(7, 5, (-1, 0))
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (3, 6)], "A", "N", "S")
    s.prop("N_Tree_Blossom_L_A", -32, 0, 0, role="setPiece", force=True, col="trunk", y=12)
    s.waypoint(24, -40)
    s.vista("E", along=-28, width=36)
    s.chest(-40, -24, 0, y=12)
    trees(s, ["N_Tree_Blossom_M_A", "N_Tree_Blossom_M_B", "N_Tree_Blossom_M_C", "N_Tree_Blossom_L_B"],
          [(-20, -48), (40, -16), (46, 34), (26, 16), (-6, 50), (52, -44), (-52, -36), (-52, 40)])
    for k, x, z, yaw, y in (("D_Swing_B", 40, 50, 0, 8), ("D_Bench_B", -20, 40, 180, 0), ("D_PicnicBlanket_A", 26, -18, 0, 0),
                            ("D_Topiary_A", -24, -16, 0, 8), ("D_Topiary_A", -24, 16, 0, 8), ("D_BirdhousePole_A", 50, 22, 0, 8)):
        s.prop(k, x, z, yaw, solid=False, force=True, y=y)
    dress(s, [("N_Leaves_Scatter_B", -10, 4), ("N_Leaves_Scatter_C", 20, 30), ("N_Leaves_Scatter_A", 40, -40),
              ("N_Leaves_Scatter_B", -50, 54), ("D_FlowerPot_A", 16, -50), ("D_FlowerPot_A", 16, 50), ("D_Bench_A", 44, -2, 270),
              ("N_Flower_Cluster_B", 36, 8), ("N_Flower_Cluster_B", -16, 56)], force=False)
    return finish(s, groves=(8, ["N_Tree_Blossom_M_A", "N_Tree_Blossom_M_B"], ["N_Bush_M_A", "N_Flower_Cluster_B"]),
                  small=["N_Flower_Tulip_A", "N_Flower_Daisy_A", "N_Flower_Bell_C"], n_patches=4)


def meadow_14(spec):
    s = Stage(spec, "Meadow_14")
    s.notes = ["Waterfall Ledge: Mossy Falls (a double fall) drop 25 studs from the ruins into a pool; a stream runs east from a",
               "stream-end pool tile to the rim and drops 96 studs into the cloud. Biggest vista: the east rim lookout."]
    s.pool(0, 5, 1, 6)
    s.stream([(2, 6), (3, 6), (4, 6), (5, 6), (6, 6), (7, 6)])
    s.ground()
    s.borders(waterfall=("W", 50))
    s.falls(-60, 25, 50, 270, 32, wide=True, cls="XL", first_role="setPiece", note="Mossy Falls")
    s.falls(66, 0, 40, 270, 96, cls="border", note="rim fall into the cloud")
    s.add("K_Cloud_L_B", 84, -104, 40, 0, cls="border")
    for c in [(3, 0), (3, 1), (3, 2), (3, 3), (3, 4)]:
        x, z = s.node_xz(c)
        s.add("T_Path_Straight_A", x, 0, z, 0, cls="path")
        s.rects.append((x - 8, z - 8, x + 8, z + 8))
    # bridges4: deck flush with the banks (y 0) across the stream bed (-2), so the walk no longer dips under it
    s.add("D_FootBridge_B", 0, -2, 40, 90, cls="detail")
    footbridge_slabs(s, 0, 40, 0, "z")
    s.add("O_ViewPlatform_A", 52, 0, 8, 270, cls="S", note="rim lookout")
    s.waypoint(-36, -40)
    s.vista("E", along=-24, width=36)
    s.chest(-52, 14, 90)
    dress(s, [("N_Reeds_A", -22, 22), ("N_Reeds_A", -34, 54), ("N_LilyPad_Cluster_A", -46, 34), ("N_Cattail_Cluster_C", -18, 54),
              ("N_Rock_M_A", 20, 30), ("N_Rock_S_A", 36, 54)], occupy=False)
    trees(s, ["N_Tree_Blossom_M_B", "N_Tree_Willow_B", "N_Tree_Blossom_M_C"], [(-44, -10), (28, -44), (40, -20), (-18, -50), (30, 10)])
    return finish(s, groves=(4, ["N_Tree_Blossom_M_B", "N_Tree_Willow_B"], ["N_Bush_M_A", "N_Rock_M_A"]),
                  spawn=[{"p": [0, 0, -20], "size": [96, 12, 64]}])


def meadow_15(spec):
    s = Stage(spec, "Meadow_15")
    s.notes = ["Cloudberry Cove: a cove bitten out of the island's south-east corner (the SE quadrant, 64 x 64, is open sky down",
               "through the whole island), the outpost on the lawn above it, Cloudberry Spring falling down the cove's west face; a",
               "floating bluff rock hangs off the south rim in the entry cone.",
               "(pass 3, 14 Dec) The cove opens the view from hub plots 3 and 4 past Meadow to Sugar Shelf; the outpost moved from",
               "the SE bluff to the NE lawn. The cove's rim, corners and lobes are built by islands/meadow_ext.py (COVE)."]
    # the cove: no ground, no props, no floor slabs; meadow_ext.py builds its rock faces in _island.json
    cove = {(i, j) for i in range(4, 8) for j in range(4, 8)}
    s.no_ground |= cove
    s.rects.append((0, 0, 64, 64))
    # (pass 5) the south row of the west half steps down with the rim (islands/meadow_ext.py SOUTH_DROP)
    s.raise_rect(0, 7, 3, 7, -8)
    s.raise_rect(4, 4, 7, 7, -64)  # the cove is sky: no terrace face toward the dropped row (no stem for 56)
    s.ground()
    s.borders()
    s.lay_path([(3, 0), (3, 1), (3, 2), (2, 2), (1, 2), (1, 3), (0, 3)], "B", "N", "W")
    s.add("K_SkyRock_M_A", 14, -14, 92, 0, cls="XL", role="setPiece", note="floats beyond the south rim")
    s.add("K_Cloud_L_D", 40, -30, 88, 0, cls="border")
    # (pass 3) lifted 30: at y -24 it sat in the sight line from plots 3 and 4 to Sugar Shelf
    s.add("K_Cloud_M_A", 86, 6, 20, 0, cls="border")
    # outpost on the NE lawn: stands 16 apart facing the path (west), the hut in the corner, the altar between them
    s.outpost((52, -50), 270, [(20, -48), (20, -32), (36, -18), (52, -18)], altar_xz=(40, -38), altar_yaw=90,
              stand_yaw=90)
    s.waypoint(-34, -40)
    s.vista("S", along=-24, width=40)
    s.chest(-52, 52, 90)
    # Cloudberry Spring: down the cove's west face from the lawn edge, into the cloud
    # (in front of the face plane; the lower half steps out 6 more, clear of the lobe's bulge under the cliff)
    s.falls(2, 0, 40, 270, 48, cls="border", note="Cloudberry Spring, down the cove's west face")
    s.falls(8, -64, 40, 270, 64, cls="border", note="Cloudberry Spring, lower fall")
    s.pieces[-1]["kit"] = "T_Waterfall_8x32_C"  # the tapered fall end (spray) at the bottom
    # (pass 5, review item 10) its mist cloud is a shell piece (islands/meadow_ext.py MISTS): stage pieces are baked
    # into the far mesh, where a cloud in the cove opens a gap in the rim
    dress(s, [("N_Bramble_Berry_A", -30, 6), ("N_Bramble_Berry_A", -44, 24), ("N_Bramble_Berry_A", 10, -4),
              ("N_Bramble_Berry_A", 58, -40)], force=False)
    trees(s, ["N_Tree_Blossom_M_A", "N_Tree_Puff_M_B", "N_Tree_Blossom_M_A"], [(-50, -14), (-20, 46), (56, -4)])
    s = finish(s, groves=(5, ["N_Tree_Blossom_M_A", "N_Tree_Puff_M_B"], ["N_Bramble_Berry_A", "N_Bush_M_A"]),
               fill=("N_Bush_M_A", "N_Bramble_Berry_A", "N_Rock_M_A"), n_patches=2,
               spawn=[{"p": [-32, 0, 0], "size": [56, 12, 112]}, {"p": [32, 0, -40], "size": [48, 12, 40]}])
    # fall barriers: the outer rim minus the cove, and the cove's two faces
    s.func["fallBarriers"] = [{"c": [64.5, 6, -32], "s": [1, 12, 64], "edge": "E"},
                              {"c": [-32, 6, 64.5], "s": [64, 12, 1], "edge": "S"},
                              {"c": [0.5, 6, 32], "s": [1, 12, 64], "edge": "E"},
                              {"c": [32, 6, 0.5], "s": [64, 12, 1], "edge": "S"}]
    return s


def meadow_16(spec):
    s = Stage(spec, "Meadow_16")
    s.notes = ["Kite Hill: an +8 hill with the kite tower, kites, and bounce pads up three floating sky ledges; the chest is on the top ledge.",
               "The west edge looks down onto Burrow Green (fenced).",
               "(pass 3, 14 Dec) The west tile column is gone: the 75-stud wall over Burrow Green steps back 16 here (Meadow_01's",
               "wall: H48 course at the cell edge, a turf ledge, the H32 course 16 in, built by islands/meadow_ext.py SETBACK)."]
    # (pass 3) the wall over Meadow_01 steps back: no ground in the west tile column, the fence 1 stud in from the new edge
    s.no_ground |= {(0, j) for j in range(8)}
    s.rects.append((-64, -64, -47, 64))
    # (v4) the hill is pulled back a tile from the east gate and the path: its corner stood 11 studs from the gate eye
    # and filled half the first view
    s.raise_rect(3, 5, 5, 6, 8)
    s.steps(2, 5, (1, 0)); s.steps(4, 4, (0, 1)); s.steps(6, 5, (-1, 0))
    # (pass 5) the south row of the east two columns steps 8 down to the rim, which drops with it (islands/meadow_ext.py
    # SOUTH_DROP); its steps and the Meadow_15 row beside it keep it reachable
    s.raise_rect(6, 7, 7, 7, -8)
    s.ground()
    s.borders(drop=None)
    s.fence_run(-47, -56, -47, 56)
    s.lay_path([(6, 3), (5, 3), (4, 3), (3, 3), (3, 2)], "A", "E", None)
    s.add("O_KiteTower_A", 0, 8, 30, 90, cls="XL", role="setPiece")
    s.slab([0, 19.5, 30], [10, 23, 10], "prop", "kite tower")
    s.occ.append((0, 30, 8))
    for k, x, top, z in (("T_Islet_Step_M_A", -36, 12, 30), ("T_Islet_Step_S_B", -46, 24, 6), ("T_Islet_Step_M_C", -28, 36, -20)):
        s.add(k, x, top - foot(k)[1], z, 0, cls="detail", note="floating sky ledge, walkable top")
        s.slab([x, top - 1, z], [10, 2, 10], "ground", "sky ledge top")
    s.chest(-28, -20, 0, y=36)
    # (12 Dec) aimed ballistically: the 92-stud/s launches topped out 21 studs up, so the 24 and 36 ledges were out of reach
    s.bounce_pad(-16, 30, (-36, 12, 30), apex=6)
    s.bounce_pad(-36, 14, (-46, 24, 6), apex=6)
    s.bounce_pad(-42, -8, (-28, 36, -20), apex=6)
    for k, x, z in (("D_Kite_A", 40, 20), ("D_Kite_B", 12, 30), ("D_Kite_C", 50, 24), ("D_Windchime_A", 28, 12),
                    ("D_Flag_A", 14, 26), ("D_Pinwheel_C", -14, 12)):
        s.prop(k, x, z, 0, solid=False)
    s.waypoint(40, -24)
    s.vista("S", along=36, width=36)
    for k, x, y, z in (("K_Cloud_L_B", 20, -110, 82), ("K_Cloud_M_E", -30, -80, 76)):
        s.add(k, x, y, z, 0, cls="border")
    trees(s, ["N_Tree_Puff_M_A", "N_Tree_Blossom_M_A"], [(-38, 52), (52, -48), (-20, -48), (10, -40)])
    # patches B and C only: A has no meadow_db texture (a new palette would be a new upload)
    return finish(s, groves=(4, ["N_Tree_Puff_M_A", "N_Tree_Blossom_M_A"], ["N_Bush_M_A", "N_Bush_S_A"]),
                  patches=PATCHES[1:])


def meadow_17(spec):
    s = Stage(spec, "Meadow_17")
    s.notes = ["Mossy Ruins: the Old Keep (a ruined tower: four 32-stud stone walls round a hollow, a doorway in the south face)",
               "stands on a +8 mound in the entry cone; ruin arches, rock arches, cairns, vine walls and a creature statue round it.",
               "Placeholder set-piece until the commissioned ruin set-piece lands. First inner-ring stage."]
    s.raise_rect(2, 0, 5, 2, 8)
    s.steps(3, 3, (0, -1))
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (2, 3), (1, 3), (1, 2), (1, 1)], "B", "S", None)
    # the Old Keep: hollow square of H32 cliff faces (face outward) with corner pieces, on the mound top (+8)
    kx, kz, y0 = 8, -36, 8
    for (fx, fz) in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        yaw = 0 if fz == -1 else 180 if fz == 1 else 270 if fx == 1 else 90
        px, pz = kx + fx * 12, kz + fz * 12
        k = "T_Cliff_Straight_H32_A" if (fx, fz) != (0, 1) else "T_Cliff_Straight_H16_A"
        s.add(k, px, y0 if k.endswith("H32_A") else y0 + 16, pz, yaw, cls="XL",
              role="setPiece" if (fx, fz) == (0, -1) else None, note="the Old Keep")
        if (fx, fz) == (0, 1):
            s.add("T_Cliff_CaveMouth_H16_A", px, y0, pz, yaw, cls="XL", note="Old Keep doorway")
    for cx_, cz_ in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        s.add("T_Cliff_CornerOut_H32_A", kx + cx_ * 12, y0, kz + cz_ * 12,
              {(1, 1): 180, (1, -1): 270, (-1, 1): 90, (-1, -1): 0}[(cx_, cz_)], cls="XL")
    s.slab([kx, y0 + 16, kz], [32, 32, 32], "prop", "Old Keep")
    s.occ.append((kx, kz, 20))
    for k, x, z, yaw, y in (("O_RuinArch_A", -24, -36, 90, 8), ("O_RuinArch_B", 36, -10, 0, 0), ("O_RuinArch_C", 36, 26, 90, 0),
                            ("N_Rock_Arch_A", -20, 30, 0, 0), ("N_Rock_Arch_B", 20, 42, 90, 0), ("O_RuinArch_A", -50, 48, 0, 0)):
        s.prop(k, x, z, yaw, col="low", force=True, y=y)
    dress(s, [("D_Cairn_A", -16, 40), ("D_Cairn_C", 50, 6), ("D_StatueCreature_A", -40, -10, 90), ("N_Wall_VineFlower_A", 24, -56, 0),
              ("N_Wall_VineFlower_B", 52, -30, 90), ("N_Clover_Patch_C", -20, 8), ("D_StoneLantern_B", 20, 10, 0),
              ("D_StoneLantern_B", -12, 20, 0), ("N_Rock_Arch_B", -46, 0, 90), ("O_RuinArch_C", 50, -48, 0), ("D_Cairn_A", 30, 50),
              ("N_Wall_VineFlower_A", -34, 50, 90), ("N_Boulder_XL_A", 48, 30), ("N_Rock_L_B", -26, 52), ("D_StatueCreature_A", 40, 12, 270)],
          force=False)
    s.waypoint(28, 44)
    s.vista("W", along=24, width=32)
    s.chest(-16, -50, 0, y=8)  # (12 Dec) out of the Old Keep's collider, on the open mound top
    trees(s, ["N_Tree_Dead_A", "N_Tree_Pine_M_C", "N_Tree_Puff_M_B"], [(48, -48), (-52, 4), (52, 46), (-36, -52)])
    return finish(s, groves=(7, ["N_Tree_Pine_M_C", "N_Tree_Puff_S_A", "N_Tree_Dead_B"], ["N_Rock_M_A", "N_Bush_M_C", "N_Rock_S_A"]),
                  small=["N_Flower_Bell_C", "N_Pebbles_A"], n_small=14, fill=("N_Rock_M_A", "N_Bush_M_C", "N_Rock_S_A"))


def meadow_18(spec):
    s = Stage(spec, "Meadow_18")
    s.notes = ["Lantern Grove: a dusk grove (Stage.lighting Density +0.06), paper-lantern strings between the trees, lantern posts.",
               "Set-piece: the Lantern Tree, a big puff tree hung with lamp strings."]
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (2, 5), (2, 4), (2, 3), (2, 2), (3, 2), (3, 1)], "B", "S", None)
    s.prop("N_Tree_Puff_L_C", 18, -18, 0, role="setPiece", force=True, col="trunk")
    for k, x, z, yaw in (("D_LampString_A", 18, -4, 0), ("D_LampString_B", 6, -18, 90), ("D_LampString_C", 30, -26, 90),
                         ("D_LampString_A", -32, 30, 0), ("D_LampString_B", 30, 30, 90)):
        s.prop(k, x, z, yaw, solid=False, force=True, occupy=False)
    for x, z in ((-12, 50), (-26, 26), (-26, -6), (12, -36), (12, 44)):
        s.prop("O_Lantern_Post_A", x, z, 0, col="trunk", force=True)
    dress(s, [("D_StoneLantern_A", 34, -26), ("D_StoneLantern_C", -44, -34), ("D_LanternCrook_A", -8, -46),
              ("D_CosyBench_A", 40, 44, 270), ("D_Campfire_B", 42, -46)], force=False)
    s.waypoint(26, 44)
    s.vista("E", along=0, width=32)
    s.chest(-52, -52, 90)
    trees(s, ["N_Tree_Puff_M_A", "N_Tree_Pine_M_A", "N_Tree_Puff_M_C", "N_Tree_Pine_M_B"],
          [(-50, 50), (-50, 16), (-46, -20), (-18, -52), (48, -52), (52, 24), (-30, 50), (44, -14)])
    return finish(s, groves=(5, ["N_Tree_Puff_M_A", "N_Tree_Pine_M_A"], ["N_Bush_M_B", "N_Fern_A"]))


def meadow_19(spec):
    s = Stage(spec, "Meadow_19")
    s.notes = ["Puff Tree Roots: the Great Puff Tree's roots reach in from the west; the Root Oak (an old oak grown through them) is",
               "the set-piece; a rock root-arch over the path, fallen root-logs. The H15 stairs run up the landmark's clear corridor.",
               "(pass 3b, 14 Dec) The middle of the north row and of the east column is open: the walls up from Meadow_10 and",
               "Meadow_12 step back 16 there (lower course at the cell edge, turf ledge, upper course 16 in; islands/meadow_ext.py)."]
    s.no_ground |= {(i, 0) for i in range(1, 7)} | {(7, j) for j in range(1, 7)}
    s.rects += [(-48, -64, 48, -46), (46, -48, 64, 48)]
    s.ground()
    s.borders()
    s.lay_path([(3, 6), (3, 5), (3, 4), (3, 3), (2, 3)], "B", "S", None)
    s.prop("N_Tree_Oak_XL_B", -30, -36, 90, role="setPiece", force=True, col=[{"c": [0, 7, 0], "s": [8, 14, 8]}])
    s.add("T_Arch_Bridge_Rock_A", 0, 0, 16, 0, cls="detail", note="root arch over the path; walkable top")
    s.slab([-14, 6, 16], [4, 12, 8], "prop", "root arch foot")
    s.slab([14, 6, 16], [4, 12, 8], "prop", "root arch foot")
    dress(s, [("N_Log_A", -42, 18, 0), ("N_Log_B", -40, 36, 90), ("N_Log_C", 26, -30, 0), ("N_Log_B", 40, 40, 0),
              ("N_Stump_C", 20, -8), ("N_Fern_B", -44, -8)], force=False)
    s.waypoint(30, 44)
    s.vista("N", along=28, width=36)
    s.chest(-52, 52, 90)
    trees(s, ["N_Tree_Puff_M_B", "N_Tree_Pine_M_C", "N_Tree_Puff_M_A"], [(36, -24), (-6, -38), (36, 14), (-20, 48)])
    return finish(s, groves=(4, ["N_Tree_Puff_M_B", "N_Tree_Pine_M_C"], ["N_Bush_M_A", "N_Fern_C", "N_Rock_M_A"]))


def meadow_20(spec):
    """Summit over cells (2,1) and (2,2): stage-local origin is the centre of (2,1); (2,2) is z = +64..+192."""
    import json
    import os
    from ..core import yaw_two
    from ..spec import REPO
    s = Stage(spec, "Meadow_20")
    s.notes = ["Puff Tree Crown: summit plaza under the Great Puff Tree (its pieces here are landmarkAssembly references for",
               "previews and validation; Islands.Meadow.Landmark is built from the assembly). Requested: landmark anchor 40 studs west",
               "(islandLocal (280, 125, 192)) so the roots stand back from the east gate (they then overhang the massif cliff to the west). Cell (2,2) holds the plaza: outpost,",
               "CrownPod altar, Alpha spot, glider pad facing east toward Sugar Shelf."]
    s.outer = set()
    plaza = {(i, j) for i in range(2, 6) for j in range(10, 14)}
    for i in range(0, 8, 2):
        for j in range(0, 16, 2):
            blk = {(i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)}
            x, z = -48 + 16 * i, -48 + 16 * j
            if blk & plaza:
                for (a, b) in blk:
                    xx, zz = -56 + 16 * a, -56 + 16 * b
                    s.add(["H_PlazaTile_A", "H_PlazaTile_C"][(a + b) % 2], xx, -2, zz, 90 * ((a * b) % 4), cls="ground")
                    s.add("T_Ground_Flat_C", xx, -6, zz, 0, cls="detail", note="under the plaza paving")
            elif j == 0:
                # (pass 3b) the north row's middle is open: the wall up from Meadow_09 steps back 16 there
                for (a_, b_) in sorted(blk):
                    if b_ == 0 and 1 <= a_ <= 5:  # x -48 to 32: the last 16 before Summit Falls keeps its edge
                        continue
                    s.add(["T_Ground_Flat_C", "T_Ground_Flat_D"][(a_ + b_) % 2], -56 + 16 * a_, -4, -56 + 16 * b_,
                          90 * ((a_ + 2 * b_) % 4), cls="ground")
            else:
                s.add(["T_Ground_Flat_32_C", "T_Ground_Flat_32_D"][(i + j) % 2], x, -4, z, 90 * ((i + j) % 4), cls="ground")
    s.slab([0, -2, 72], [128, 4, 240], "ground", "floor, both cells")
    s.slab([-56, -2, -56], [16, 4, 16], "ground", "floor, north-west corner")
    s.slab([48, -2, -56], [32, 4, 16], "ground", "floor, north-east corner")
    a = json.load(open(os.path.join(REPO, "assets", "kit", "assemblies", "L_GreatPuffTree.json")))
    LX = -40
    for p in a["pieces"]:
        if any(t in p["kit"] for t in ("Trunk", "Roots", "Hollow", "Canopy", "Crown")):
            s.add(p["kit"], LX, 0, 0, 0, cls="landmark", role="setPiece" if "Trunk" in p["kit"] else None,
                  landmarkAssembly=True)
    s.gate_arch("E")
    path = [(48, 0), (48, 16), (48, 32), (48, 48), (48, 64), (48, 80), (32, 80), (16, 80), (0, 80), (0, 96)]
    for n, (x, z) in enumerate(path):
        prev = path[n - 1] if n else (64, 0)
        nxt = path[n + 1] if n + 1 < len(path) else (0, 112)
        a1 = (max(-1, min(1, int((prev[0] - x) / 16))), max(-1, min(1, int((prev[1] - z) / 16))))
        a2 = (max(-1, min(1, int((nxt[0] - x) / 16))), max(-1, min(1, int((nxt[1] - z) / 16))))
        if a1[0] == -a2[0] and a1[1] == -a2[1]:
            s.add("T_Path_Straight_B", x, 0, z, 0 if a1[0] == 0 else 90, cls="path")
        else:
            s.add("T_Path_Corner_B", x, 0, z, yaw_two((0, -1), (1, 0), a1, a2), cls="path")
        s.rects.append((x - 8, z - 8, x + 8, z + 8))
    # QA4 (21 Dec): no O_GliderPad_A art under the island portal (the pad was a leftover prop there)
    s.func["gliderPad"] = {"p": [44, 0, 168], "yaw": 270, "to": "Candy_01"}
    # pass 11 island11: the island portal (replaces the glider; BuildStages builds the arch, World/Portals buys and travels)
    s.func["islandPortal"] = {"p": [44, 0, 168], "yaw": 0, "to": "Candy_01"}
    s.occ += [(44, 168, 9)]
    s.keep += [(0, 128, 16)]
    s.outpost((-40, 160), 90, [(-44, 98), (-44, 114), (-44, 130), (-44, 146)], altar_xz=(-24, 160), altar_yaw=90, stand_yaw=90)
    s.func["alphaSpot"] = {"p": [0, 0, 128], "ring": 18}
    s.func["flockNest"] = {"p": [-40, 0, 64]}
    s.func["summit"] = {"badge": "SummitMeadow", "p": [0, 0, 128]}
    s.chest(LX, 15, 180)
    s.waypoint(44, 128)
    s.func["vista"] = {"edge": "S", "c": [0, 0, 180], "size": [40, 3, 24], "maxHeight": 3}
    for k, x, z, yaw in (("D_Flag_A", -12, 112, 0), ("D_Flag_A", 12, 112, 0), ("D_Flag_A", -12, 144, 0), ("D_Flag_A", 12, 144, 0),
                         ("D_StatueCreature_B", -28, 100, 90), ("D_StatueCreature_B", 28, 100, 270), ("D_CosyBench_A", 52, 120, 270),
                         ("D_BirdhousePole_A", -48, 52, 0)):
        s.prop(k, x, z, yaw, solid=False, force=True)
    for x, z in ((-52, 80), (52, 92), (-52, 176), (30, 184), (54, 40)):
        s.prop(["N_Tree_Blossom_M_B", "N_Tree_Puff_M_C"][(x + z) % 2], x, z, col="trunk", force=True)
    for k, x, z in (("N_Bush_L_A", -24, 64), ("N_Bush_M_A", 24, 56), ("N_Bush_L_A", -56, 140), ("N_Bush_M_A", 56, 140),
                    ("N_Bush_M_A", -8, 64), ("N_Bush_M_A", 56, 20), ("N_Rock_L_B", 30, -38)):
        s.prop(k, x, z, solid=False, force=True)
    for along in range(-56, 57, 16):
        if abs(along) > 8:
            # (pass 3b) along the open middle of the north row the edge is 16 in
            s.add("T_Rim_Parapet_16_A", along, 0, -47 if -48 < along < 32 else -63, 0, cls="border")
        if abs(along) > 24:
            s.add("T_Rim_Parapet_16_C", along, 0, 191, 180, cls="border")
    for z in range(-56, 185, 16):
        s.add("T_Rim_Parapet_16_A", -63, 0, z, 90, cls="border")
        if z > 64:
            s.add("T_Rim_Parapet_16_C", 63, 0, z, 270, cls="border")
    s.scatter(["N_Flower_Daisy_A", "N_Flower_Tulip_A", "N_GrassTuft_C"], 24, region=(-60, 60, 60, 190), spacing=2)
    s.gate_funcs()
    s.func["spawnZones"] = [{"p": [0, 0, 124], "size": [104, 12, 100]}]
    s.func["stageZone"] = {"p": [0, -10, 64], "size": [112, 60, 240]}
    return s


# ---------------------------------------------------------------------------------------------------------------------
def massif(s: Stage):
    """Massif cell: 2 x 2 masses (64 studs) at the quarter levels, cliffs up to higher neighbours, a pine wood."""
    th = s.theme
    L = s.levels
    for qi in (0, 1):
        for qj in (0, 1):
            top = L[qi * 4][qj * 4]
            hb = th["massif_border"]["low"]
            k = th["massif_mass"]["low"][(qi + 2 * qj + s.cell[0]) % 2]
            s.add(k, -32 + 64 * qi, top - hb - s.floor, -32 + 64 * qj, 90 * ((qi * 3 + qj + s.cell[1]) % 4), solid=True,
                  cls="massif")
    for e in "NSWE":
        wf = 8 if (s.cell == (2, 3) and e == "N") else None
        s.wall(e, waterfall_at=wf)
        if wf is not None:
            # Massif Falls, upper: from the summit spring down the 69-85 stud wall onto the massif
            lv = s.spec.neighbour_levels(s.cell, e)[0]
            s.falls(8, lv - s.floor, -60, 180, lv - L[4][0] + 8, wide=True, cls="border", note="Massif Falls (upper)")
    pines = ["N_Tree_Pine_L_A", "N_Tree_Pine_M_A", "N_Tree_Pine_M_B", "N_Tree_Pine_M_C", "N_Tree_Puff_M_B"]
    n = 0
    for _ in range(80):
        if n >= 4:  # (pass 3b: 9 -> 6, pass 5: 5, pass 6: 4; pays for the stepped walls, ledge trees and falls)
            break
        x, z = [round(float(v)) for v in s.rng.uniform(-50, 50, 2)]
        qi, qj = int(x > 0), int(z > 0)
        top = L[qi * 4][qj * 4]
        if abs(x) < 6 or abs(z) < 6 or abs(x) > 54 or abs(z) > 54:
            continue
        if any(abs(x - ox) < 9 and abs(z - oz) < 9 for ox, oz, _r in s.occ):
            continue
        mass = next(p for p in s.pieces if p.get("class") == "massif" and (p["p"][0] > 0) == (x > 0) and (p["p"][2] > 0) == (z > 0))
        y = surface_y(mass, x, z)
        if y is None:
            continue
        k = pines[n % len(pines)]
        s.add(k, x, y, z, 90 * (n % 4), cls="L")
        s.occ.append((x, z, 5))
        n += 1
