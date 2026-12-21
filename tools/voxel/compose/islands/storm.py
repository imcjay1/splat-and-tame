"""Thunderhead (island 4, Storm): composer parameters, the 20 stage recipes and the massif recipe.

Run: python3 tools/voxel/compose/cli.py Storm [--stages Storm_07 ...] [--shell] [--review out.png]

v3 (11 Dec 2026): brighter storm palettes, a storm-skinned massif (St_Massif_Mass_64), storm waterfalls and streams
(dark water, foam), columnar slate cliff walls, and every stage dressed with placed compositions (rod arrays, turbine
rows, cloud groves, marsh pools, wrecked kites, crackling pylons) before the open-floor fill.

Terrain ideas, one per stage (the set-piece is the hero in the entry cone; no hero is used on more than two stages):
  1 landing under Massif Falls        2 slate terraces           3 puddle lake fed by a storm stream  4 rod field and the Rod Falls
  5 wind channel between ridges       6 sunken rain garden, Rain Falls and channels   7 one walkable cloud floor
  8 static marsh under Marsh Falls    9 quarry pit with a bolt-stone rim   10 forge dais        11 river docks
 12 turbine farm on a raised strip   13 lightning lanes          14 cyclone bowl            15 cloud terraces to the outpost
 16 volt ruins and the airship wreck 17 hail hills              18 the eye (calm bowl)     19 knife ridge climb
 20 summit plaza
"""
from __future__ import annotations

import math

from .. import exterior
from ..core import Stage, foot, EDGES, surface_y, yaw_for, rot  # noqa: F401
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
    # one skin for the whole shell: Static Marsh's teal storm moss on slate
    "massif_palette": "Storm_C",
    "summit_cells": [(2, 2)],
    "entry_edge": "S",
    "landmark_palette": "storm_e",
    "core_top": -10.0,
}

CLIFFS = {
    4: ("T_Terrace_Edge_Straight", "T_Terrace_CornerOut", 4),
    8: ("T_Terrace8_Edge_Straight", "T_Terrace8_CornerOut", 8),
    12: ("T_Terrace12_Edge_Straight", "T_Terrace12_CornerOut", 8),
    16: ("St_CliffWall_H16", "T_Cliff_CornerOut_H16", 6),
    32: ("St_CliffWall_H32", "T_Cliff_CornerOut_H32", 8),
    48: ("St_CliffWall_H48", "T_Cliff_CornerOut_H48", 8),
}
# rock1 floating-island exterior (tools/voxel/README.md "Exterior kit"): the lite rim (cliffs at most H32, fewer
# extras) and the island's own columnar slate walls (walls=False), so the shell lands at about +20%. Every theme below
# is built from BASE, so every stage lays plain tiles to the cell edge and the shell's cliffs and lips are the rim.
EXT = exterior.preset("storm", lite=True, walls=False, n_pinnacles=3, n_stalactites=8, n_fragments=8, rim_hang_every=5,
                       n_under_hang=6, bluff_height=[(60, 48), (16, 32), (-1e9, 24)])

# (layout/storm5, review pass 5 items 8 and 12) stage and massif walls: St_BasaltCliff on the rock-cliff contract
# (exterior _rock_wall: runs of 64/32 pieces, fillers of 16 and 8) instead of the straight 6-deep St_CliffWall
# courses. Columns set back in bays and buttresses with broken tops, one variant a stage (seeded; unique-mesh budget),
# and a sealed dark-lined cavity so a camera that clips in sees a dark face. rim_rock() drops the turf lips (the columns
# carry their own tops) and turns outer-edge risers back to T_Rock. The outer rim (the shell) keeps EXT's T_Rock cliffs.
WALL_EXT = dict(EXT, walls=True, cliff="St_BasaltCliff_{w}_H{h}_{v}", heights=[48, 32, 16, 8], wall_variants=1)

BASE = {
    "exterior": WALL_EXT,
    "ground_flat": ["St_Ground_Flags_16_A", "St_Ground_Flags_16_D"],
    "ground_detail": ["St_Ground_Flags_16_A"],
    "ground_detail_frac": 0.0,
    "ground_32": ["St_Ground_Flags_32_A", "St_Ground_Flags_32_B"],
    # wet rock lies in irregular blobs (noise above a threshold), about a quarter of the ground, never cell by cell
    "ground_wet": {"flat": "St_Ground_Wet_16_A", "big": ["St_Ground_Wet_32_A"], "frac": 0.24, "scale": 44.0},
    "variants": ["A", "B"],
    "rim": ["T_Ground_Edge_Straight_A"],
    "cliffs": CLIFFS,
    "wall_heights": [48, 32, 16, 12, 8],
    "outpost": "St_OutpostHutStorm_A",
    # one variant each: the unique-mesh cap (48 of 50) is better spent on compositions
    "waterfall": ["St_Waterfall_8x32_A"],
    "stream": ["St_Stream_Straight_A"],
    "stream_bend": "St_Stream_Bend_A",
    "massif_mass": {"low": ["T_Massif_Mass_64_A", "T_Massif_Mass_64_B"], "high": ["St_Massif_Mass_64_A", "St_Massif_Mass_64_B"]},
}


def th(**kw):
    d = dict(BASE)
    d.update(kw)
    return d


# The shell (outer bluffs, massif inner walls) is seen from far off and runs to ~130 wall pieces: it takes the lite
# bluff walls. Stages pass their own theme (BASE or a variant), so their walls keep the full columnar cliff.
SHELL = th(exterior=EXT, cliffs={**CLIFFS, 32: ("St_BluffWall_H32", "T_Cliff_CornerOut_H32", 8), 48: ("St_BluffWall_H48", "T_Cliff_CornerOut_H48", 8)})
PARAMS["theme"] = SHELL


WET = th(ground_wet={**BASE["ground_wet"], "frac": 0.30, "salt": 11})
SCORCH = th(ground_flat=["St_Ground_Scorch_16_A"], ground_32=["St_Ground_Scorch_32_A", "St_Ground_Scorch_32_B"],
            ground_detail=["St_Ground_Flags_16_A"], ground_detail_frac=0.12, ground_wet=None)
# marsh: wet 32-stud tiles (one translucent part each) on flagstone 16s, so the water budget goes on pools and falls
MARSHY = th(ground_wet={**BASE["ground_wet"], "frac": 0.21, "salt": 23})
CLOUD = th(ground_flat=["St_CloudFloor_16_A"], ground_32=["St_CloudFloor_32_A"],
           ground_detail=["St_CloudFloor_16_C"], ground_detail_frac=0.12, ground_wet=None, rim=["St_CloudFloor_Edge_16_A"],
           rim_corner="St_CloudFloor_CornerOut_16_A", rim_corner_in="St_CloudFloor_CornerIn_16_A")

ROCKS = ["N_Rock_M_A", "N_Rock_M_B", "N_Rock_M_C"]
ROCK_L = ["N_Rock_L_A", "N_Rock_L_B"]
BOULD = ["N_Boulder_XL_A", "N_Boulder_XL_B"]
DEAD = ["N_Tree_Dead_A", "N_Tree_Dead_B"]
CHARGED = ["St_ChargedRockNF_A", "St_ChargedRockNF_B", "St_ChargedRockNF_C"]
BOLT = ["St_BoltStoneNF_A", "St_BoltStoneNF_B", "St_BoltStoneNF_C"]
WISP = ["St_CloudWisp_A", "St_CloudWisp_B", "St_CloudWisp_C"]
MARSH = ["St_MarshReeds_A", "St_MarshReeds_B"]
FLOWER = ["St_StormFlower_A", "St_StormFlower_B", "St_StormFlower_C"]
SOCK = ["St_WindSock_A", "St_WindSock_B", "St_WindSock_C"]
VANE = ["St_WeatherVane_A", "St_WeatherVane_B", "St_WeatherVane_C"]
ROD_M = ["St_LightningRod_M_A", "St_LightningRod_M_B", "St_LightningRod_M_C"]
HAIL = ["St_HailMound_A", "St_HailMound_B", "St_HailMound_C"]
CALM = ["St_CalmStones_A", "St_CalmStones_B", "St_CalmStones_C"]
CTREE_M = ["St_CloudTree_M_A", "St_CloudTree_M_B", "St_CloudTree_M_C"]
CLOUD_M = ["K_Cloud_M_A", "K_Cloud_M_B", "K_Cloud_M_D"]
TURB = ["St_TurbineSmall_A", "St_TurbineSmall_B", "St_TurbineSmall_C"]
# one stand per upgrade, in Config.Upgrades standOrder: Fire Rate, Range, Paint Power, Pen Space
STAND = ["St_UpgradeStandStorm_A", "St_UpgradeStandStorm_B", "St_UpgradeStandStorm_C", "St_UpgradeStandStorm_D"]
LAMP = ["O_Lantern_Post_A", "O_Lantern_Post_B"]
STEPS = ["D_SteppingStones_A", "D_SteppingStones_B"]
KITE = ["St_WreckedKite_A", "St_WreckedKite_B", "St_WreckedKite_C"]
PYLON = ["St_Pylon_A", "St_Pylon_B", "St_Pylon_C"]
PUDDLE = ["St_Puddle_A", "St_Puddle_B"]
LOW = ("N_Rock_S_A", "St_CloudWisp_A", "St_ChargedRockNF_A")
FILL = ("St_ChargedRockNF_B", "N_Rock_M_A", "St_ChargedRockNF_C")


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


# ---- compositions ---------------------------------------------------------------------------------------------------
# Each is a small, hand-set group placed as one idea (an arrangement with a centre and a facing), not scatter. Members
# that would land on the path, a gate, the vista or another prop are skipped, so a group can sit close to the route.
def group(s, cx, cz, yaw, items, col=None, force=False, search=20):
    """items: (kit, dx, dz[, piece yaw]) in group-local studs; the group turns by yaw (90-degree steps). The first item
    is the anchor: if it does not fit at (cx, cz) the whole group slides to the nearest spot within `search` studs where
    it does. The rest sit snug round it (their keep-out radius is 0.6 of their footprint)."""
    R = rot(yaw)

    def at(it, ox, oz):
        v = R @ [it[1], 0.0, it[2]]
        return round(ox + v[0]), round(oz + v[2])

    def fits(k, x, z, r):
        tall = foot(k)[1] > 3
        return s.level_ok(x, z, min(4, r)) and s.free(x, z, r) and not (tall and s.in_vista(x, z, r)) and s.kit_ok(k)

    a0 = items[0]
    ra = max(foot(a0[0])[0], foot(a0[0])[2]) / 2
    spot = None
    if force:
        spot = (cx, cz)
    else:
        cands = [(cx, cz)] + [(cx + d * math.cos(t), cz + d * math.sin(t)) for d in range(4, search + 1, 4)
                               for t in [i * math.pi / 4 for i in range(8)]]
        for ox, oz in cands:
            x, z = at(a0, ox, oz)
            if fits(a0[0], x, z, ra):
                spot = (ox, oz)
                break
    if spot is None:
        _miss(s, a0[0], cx, cz, "no spot")
        return 0
    n = 0
    for m, it in enumerate(items):
        k = it[0]
        x, z = at(it, *spot)
        ky = (it[3] + yaw) % 360 if len(it) > 3 and it[3] is not None else None
        hh = foot(k)[1]
        c = col if col is not None else ("foot" if hh >= 8 else None)
        r = max(foot(k)[0], foot(k)[2]) / 2 * (1.0 if m == 0 else 0.6)
        if not force and not s.level_ok(x, z, min(4, r)):
            _miss(s, k, x, z, "level")
            continue
        if not force and hh > 3 and s.in_vista(x, z, max(foot(k)[0], foot(k)[2]) / 2):
            _miss(s, k, x, z, "vista")
            continue
        if s.prop(k, x, z, ky, solid=False if c is None else None, col=c, force=force, r=r):
            n += 1
        else:
            _miss(s, k, x, z, "taken")
    return n


def _miss(s, k, x, z, why):
    import os
    if os.environ.get("STORM_DEBUG"):
        r = max(foot(k)[0], foot(k)[2]) / 2
        print(f"  {s.sid} skip {k} at ({x}, {z}) {why}{' vista' if s.in_vista(x, z, r) else ''}"
              f"{'' if s.free(x, z, r) else ' notfree'}")


def rod_array(s, cx, cz, yaw=0, big=True):
    """Rod array: the array mast (or a tesla coil) with a ring of charged rocks and bolt stones round its foot."""
    items = [("St_RodArray_A" if big else "St_TeslaCoil_A", 0, 0, 0)]
    items += [(CHARGED[0], -16, 10), (BOLT[1], 16, 12), (CHARGED[2], 0, 18)]
    return group(s, cx, cz, yaw, items)


def rod_row(s, x0, z0, dx, dz, n, kits=ROD_M):
    """A fence of lightning rods (each carries one Neon tip)."""
    return group(s, x0, z0, 0, [(kits[i % len(kits)], dx * i, dz * i, 0) for i in range(n)], col="trunk")


def turbine_row(s, x0, z0, dx, dz, n, yaw=0):
    """A wind row: small turbines in a line, all turned into the same wind, a wind sock at the head."""
    return group(s, x0, z0, 0, [(TURB[i % 3], dx * i, dz * i, yaw) for i in range(n)] + [(SOCK[0], -dx, -dz, yaw)], col="trunk")


def cloud_grove(s, cx, cz, yaw=0, n=2):
    """Cloud grove: cloud trees on a mossy rise with wisps caught low between the trunks."""
    items = [(CTREE_M[0], 0, 0), (CTREE_M[1], 14, 6), (CTREE_M[2], -6, 14)][:n]
    items += [(WISP[0], 8, -8, 0), (WISP[1], -12, 2, 90), (WISP[2], 18, 16, 0), ("N_Rock_M_B", 6, 18)]
    return group(s, cx, cz, yaw, items)


def marsh_pool(s, cx, cz, yaw=0, glow=True):
    """Marsh pool: a static pool (or a plain puddle) ringed with reed beds and a dead tree."""
    items = [("St_StaticPool_A" if glow else PUDDLE[0], 0, 0)]
    items += [(MARSH[0], -9, -4), (MARSH[1], 8, -6), (MARSH[0], 4, 9), (MARSH[1], -6, 9), (DEAD[0], 12, 10)]
    return group(s, cx, cz, yaw, items)


def kite_wreck(s, cx, cz, yaw=0):
    """A squall-downed kite: the kite, its tail across the turf, a toppled wind sock and a rock it hit."""
    items = [(KITE[0], 0, 0, 0), (SOCK[1], 12, -4, 90), ("N_Rock_M_A", -8, 6), (CHARGED[1], 6, 10)]
    return group(s, cx, cz, yaw, items)


def pylon_line(s, x0, z0, dx, dz, n, kits=("St_Pylon_C", "St_Pylon_A")):
    """Crackling pylons in a line (one Neon spark each)."""
    return group(s, x0, z0, 0, [(kits[i % len(kits)], dx * i, dz * i, 0 if dz else 90) for i in range(n)], col="trunk")


def falls_in(s, e, along, drop_extra=4, note=None, role=None, outer=True):
    """Waterfall down this stage's wall on edge e (the wall was built with waterfall_at=along)."""
    lv = s.spec.neighbour_levels(s.cell, e)
    k = max(0, min(7, int((along + 64) // 16)))
    rise = lv[k] - s.floor
    dx, dz = EDGES[e]
    yaw = yaw_for((0, -1), (-dx, -dz))
    x, z = (dx * 60, along) if dx else (along, dz * 60)
    s.falls(x, rise, z, yaw, rise + drop_extra, wide=True, cls="XL" if role else "border", first_role=role, note=note)
    # (v4) the 16-stud slot alone read as a thin stripe from the gates: an outer column each side spills over the wall
    # lip in front of its face (32 studs of water in all), and spray clouds and foam wisps sit at the foot
    for side in ((-12, 12) if outer else ()):
        sx, sz = (x - dx * 5, along + side) if dx else (along + side, z - dz * 5)
        y = rise - 32
        while y + 32 > -drop_extra + 0.1:
            s.add(s.theme["waterfall"][0], sx, y, sz, yaw, cls="border", note=(note or "falls") + " (outer column)")
            y -= 32
    for n, (side, out, up) in enumerate(((-9, 7, 0.0), (6, 8, 0.0), (-2, 6, 3.0))):
        wx, wz = (x - dx * out, along + side) if dx else (along + side, z - dz * out)
        s.add(WISP[n % 3], wx, up, wz, (yaw + 90 * n) % 360, cls="detail", note="falls spray and foam")
    s.keep.append((x - dx * 10, z - dz * 10, 16))


def line_path(s, pool=("St_ChargedRockNF_A", "St_ChargedRockNF_C", "St_CloudWisp_A"), stride=16, off=12):
    """Low props alongside the path (the 8-stud corridor keeps the fill from reaching the strips next to it). v4: no
    longer one prop every 16 studs, alternating sides, which read as scatter: the path runs in beats of bare stretches
    and small clumps (a lead prop with one or two companions, tufts between), at varied distances from the edge and
    shifted along the path, so the dressing gathers where it would collect (corners, ends) and lets the path breathe."""
    paths = [p for p in s.pieces if p.get("class") == "path"]
    rng = s.rng
    for n, p in enumerate(paths):
        x, _y, z = p["p"]
        corner = "Corner" in p["kit"] or "Tee" in p["kit"]
        if not corner and rng.random() < 0.45:
            continue
        side = 1 if rng.random() < 0.5 else -1
        horiz = p.get("yaw", 0) % 180 == 90
        along = float(rng.uniform(-6, 6))
        d = off + float(rng.uniform(-1.5, 4))
        ax, az = (x + along, z + side * d) if horiz else (x + side * d, z + along)
        lead = pool[int(rng.integers(len(pool)))]
        if not (s.free(ax, az, 3, pad=1) and s.level_ok(ax, az, 3) and s.prop(lead, round(ax), round(az), None, solid=False)):
            continue
        for m in range(int(rng.integers(1, 3)) + (1 if corner else 0)):
            ang = float(rng.uniform(0, 6.283))
            cx, cz = round(ax + 5.5 * math.cos(ang)), round(az + 5.5 * math.sin(ang))
            k = "N_GrassTuft_C" if m == 0 else pool[(n + m) % len(pool)]
            if s.free(cx, cz, 2, pad=0.5) and s.level_ok(cx, cz, 2):
                s.prop(k, cx, cz, None, solid=False, r=2)


def fill2(s, pool=("N_Rock_M_A", "St_ChargedRockNF_A", "N_Rock_M_B"), target=0.10, budget=38000, max_add=40):
    """Like Stage.fill_open but walks every empty spot (not just the 300 emptiest, which sit on the path corridor)."""
    import numpy as np
    # past the unique-mesh cap only kits already on the stage can be added: fall back to its own 2 to 10 stud props
    pool = [k for k in pool if s.kit_ok(k)] or sorted({p["kit"] for p in s.pieces if p.get("class") in ("L", "M", "S")
                                                       and 2 <= foot(p["kit"])[1] <= 10}) or list(pool)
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


def baked(k, pal):
    from ..core import index as _idx
    m = _idx().get(k)
    return bool(m) and pal.lower() in (m.get("palettes") or [])


# substitutes for dressing that has no texture in a stage's palette (a new palette is a new upload): a sibling variant
# of the same family first, else these
SUBST = {"N_Cattail_Cluster": "St_MarshReeds_A", "N_Rock_S": "St_ChargedRockNF_A", "N_Rock_L": "N_Rock_M_A",
         "N_Rock_M": "N_Rock_M_A", "K_SkyRock_S": "N_Rock_M_B", "N_Boulder_XL": "N_Rock_M_A", "K_Cloud_S": "St_CloudWisp_A"}


def bake_safe(s):
    for pc in s.pieces:
        k, pal = pc["kit"], pc.get("palette") or s.palette
        if baked(k, pal) or pc.get("role") or pc.get("class") in ("ground", "path", "border", "gate", "func"):
            continue
        stem, v = k.rsplit("_", 1)
        sib = [f"{stem}_{c}" for c in "ABCDEF" if c != v and baked(f"{stem}_{c}", pal)]
        if sib and abs(foot(sib[0])[1] - foot(k)[1]) < 3:
            pc["kit"] = sib[0]
        elif stem in SUBST:
            pc["kit"] = SUBST[stem]


def finish(s, scat=(), fill=FILL, spawn=None, budget=37500, tufts=True, edge=None):
    if edge:
        line_path(s, edge)
    else:
        line_path(s)
    for pool, n, kw in scat:
        if kw.get("solid") is not False:
            kw.setdefault("col", "foot")
        s.scatter(list(pool), n, budget=budget, **kw)
    if tufts:
        s.scatter(["N_GrassTuft_C"], 4, spacing=1, budget=budget)
    fill2(s, target=0.12, budget=budget + 1500)
    s.fill_open(list(fill), target=0.10, budget=budget + 1000, low=LOW)
    bake_safe(s)
    return s.finish(spawn)


def rim_rock(s):
    """Outer-edge risers (Stage.rim_risers, built with the stage theme's wall cliff) go back to the rim's T_Rock
    cliffs: they stand on the shell's rock rim and meet its CornerOut caps, so basalt there would mix two rocks."""
    keep = []
    for pc in s.pieces:
        k = pc["kit"]
        if pc.get("riser") and k.startswith("St_BasaltCliff_"):
            k = pc["kit"] = "T_Rock_Cliff_" + k[len("St_BasaltCliff_"):]
        if pc.get("riser") and k.startswith("T_Rock_"):
            # the riser variants follow the stage's wall pick: prefer a variant already baked in this palette (a new
            # palette on a T_ piece is a new atlas bake in another modeller's entries)
            pal = pc.get("palette") or s.palette
            stem, v = k.rsplit("_", 1)
            if not baked(k, pal):
                sib = [f"{stem}_{c}" for c in "ABC" if baked(f"{stem}_{c}", pal)]
                if sib:
                    pc["kit"] = sib[0]
        elif pc.get("class") == "border" and k.startswith("T_Rock_Lip_") and not pc.get("riser"):
            # no turf lips on the basalt walls: the columns carry their own broken, mossy tops (and the lips were
            # T_ meshes in ten new palettes, over the stages' unique-mesh budget)
            continue
        keep.append(pc)
    s.pieces[:] = keep


def base(s, route, ie, oe, wp, vista, chest_at, variant="A", drop="parapet", waterfall=None):
    s.ground()
    s.borders(drop=drop, waterfall=waterfall)
    rim_rock(s)
    s.lay_path(route, variant, ie, oe)
    s.waypoint(*wp)
    s.keep.append((wp[0], wp[1], 16))
    for q in ("gateIn", "gateOut"):
        if s.func.get(q):
            s.keep.append((s.func[q]["p"][0], s.func[q]["p"][2], 18))
    s.vista(vista[0], vista[1], 40)
    s.chest(*chest_at)


def slate_faces(s):
    """Swap the 8-stud turf terrace faces for St_BasaltCliff_16_H8 (same face line; the overlapping ends inside the
    dais close the outer corners, so the turf corner pieces go)."""
    keep = []
    for pc in s.pieces:
        k = pc["kit"]
        if k.startswith("T_Terrace8_Edge_Straight_"):
            dep = foot(k)[2]
            R = rot(pc["yaw"])
            back = R @ [0.0, 0.0, 1.0]          # the face points along -Z of the piece; move its back to the tile edge
            off = (dep - 6) / 2
            # (storm5) basalt instead of the 6-deep St_CliffWall_H16: the column fronts on the old face line (the
            # path runs along the south face, so nothing juts onto the lower floor), the piece 20 deep under the
            # dais, top 1 under the tiles (one variant: unique-mesh budget)
            off += 10 - 3
            pc.update(kit="St_BasaltCliff_16_H8_A", p=[pc["p"][0] + back[0] * off, pc["p"][1] - 1, pc["p"][2] + back[2] * off])
        elif k.startswith("T_Terrace8_CornerOut_"):
            continue
        keep.append(pc)
    s.pieces[:] = keep


# ---------------------------------------------------------------------------------------------------------------------
def storm_01(spec):
    s = Stage(spec, "Storm_01", theme=MARSHY)
    s.notes = ["Squall Landing: Massif Falls pours 30 studs off the massif into the landing pool; the Rod Tower beacon stands",
               "on the west lawn. Downed kites from the squall lie across the turf; the first outpost on a raised bluff (+4) east."]
    s.raise_rect(5, 0, 7, 2, 4)
    s.steps(4, 1, (1, 0))
    s.pool(1, 0, 2, 1)
    s.gate_arch("S")
    base(s, walk((3, 6), (3, 3), (0, 3)), "S", "W", (24, 36), ("S", -26, 32), (-48, -50, 90), waterfall=("N", -24))
    falls_in(s, "N", -24, note="Massif Falls into the landing pool")
    hero(s, "St_RodTower_A", -26, -14)
    # QA4 (21 Dec): no glider pad art on the landing (it sat beside the way-back island portal; Storm_20 keeps its pad)
    storm_outpost(s, (44, -48), 0, [(22, -28), (36, -36), (52, -38), (32, -52)], (52, -20), 270, y=4)
    kite_wreck(s, -44, 14, 0)
    kite_wreck(s, 36, -6, 90)
    group(s, -46, -22, 0, [(MARSH[0], 0, 0), (MARSH[1], 8, 4), ("N_Rock_M_B", -4, 8)])
    dress(s, [(VANE[0], -4, 20), ("St_RainBarrel_A", 14, 52), ("St_RainBarrel_B", 20, 52)])
    # pass 11 island11: the way back to the Glassreach summit portal
    s.func["islandPortal"] = {"p": [10, 0, 38], "yaw": 270, "to": "Crystal_20", "back": True}
    return finish(s, [(ROCKS, 3, {"spacing": 3})], budget=37000,
                  spawn=[{"p": [0, 0, 30], "size": [90, 12, 50]}, {"p": [-20, 0, -10], "size": [50, 12, 40]}])


def storm_outpost(s, hut, hyaw, stands, altar, ayaw=0, syaw=0, y=None):
    s.prop(s.theme["outpost"], hut[0], hut[1], hyaw, col="foot", force=True, role="outpost", y=y)
    st = []
    for n, (sx, sz) in enumerate(stands):
        pc = s.prop(STAND[n], sx, sz, syaw, col="foot", force=True, role="stand", y=y)
        st.append({"p": pc["p"], "yaw": pc["yaw"], "slot": n + 1})
    s.func["stands"] = st
    pc = s.prop(s.theme["egg_altar"], altar[0], altar[1], ayaw, col="foot", force=True, role="eggAltar", y=y)
    s.func["eggAltar"] = {"p": pc["p"], "yaw": pc["yaw"], "eggId": s.st.get("eggId")}


def storm_02(spec):
    s = Stage(spec, "Storm_02", theme=BASE)
    s.notes = ["Slate Steps: three slate terraces climb to the spire crown under the 55-stud massif wall; a line of crackling",
               "pylons follows the top terrace, rod rows guard the stairs."]
    s.raise_rect(0, 0, 7, 2, 4)
    s.raise_rect(2, 0, 6, 1, 8)
    s.steps(1, 3, (0, -1)); s.steps(5, 3, (0, -1)); s.steps(3, 2, (0, -1))
    base(s, walk((6, 3), (0, 3)), "E", "W", (40, 26), ("S", 20, 28), (-50, -48, 90))
    hero(s, "St_SlateSpire_A", -20, -30)
    for (x, z, k, y) in [(10, -36, "St_SlateTerrace_A", 0), (-44, -36, "St_SlateTerrace_B", 90), (30, -50, "St_SlateTerrace_C", 180)]:
        s.prop(k, x, z, y, col="foot", force=True, y=8)
    s.prop("St_SlateSpire_B", 40, -34, 0, col="foot", force=True, y=8)
    pylon_line(s, -36, -52, 24, 0, 4)
    rod_row(s, -30, -12, 12, 0, 2)
    group(s, 52, 48, 0, [("St_RuinTower_A", 0, 0, 0), (BOLT[0], -12, -6), (ROCKS[1], -4, -14)])
    group(s, -40, 34, 0, [("N_Rock_Arch_A", 0, 0, 0), ("D_Cairn_A", 14, 6), (DEAD[1], -10, 12)])
    kite_wreck(s, 10, 42, 270)
    # (ext) the south strip (rim tiles until the exterior) is walkable floor now: storm-struck rocks along the turf lip,
    # west of the vista opening (they also break the rim line seen from the hub and the glide in)
    dress(s, [(BOLT[2], -44, 55, 0), (CHARGED[0], -27, 56, 90), ("N_Rock_M_B", -12, 54, 0)], force=True)
    return finish(s, [(ROCKS, 3, {"spacing": 3})], edge=("D_Cairn_A", CHARGED[1], "N_Rock_M_A", "D_Cairn_B"))


def storm_03(spec):
    s = Stage(spec, "Storm_03", theme=MARSHY)
    s.notes = ["Puddle Flats: a storm stream runs in from the west rim and widens into the puddle lake; stepping stones cross",
               "the lake to the tesla-green rod on the far shore. Marsh pools and reed beds on the south shore."]
    s.stream([(0, 4), (0, 3), (0, 2), (0, 1), (1, 1)])
    s.pool(1, 0, 3, 1)
    base(s, walk((6, 3), (3, 3), (3, 0)), "E", "N", (30, -24), ("S", -20, 28), (-50, 44, 0), drop="parapet")
    hero(s, "St_LightningRod_M_C", 16, -24, 0)
    for x, z in [(-40, -14), (-28, -8), (-16, -14), (-4, -20), (6, -30)]:
        s.prop(STEPS[(x + z) % 2], x, z, 0, solid=False, force=True, y=-1.5, occupy=False)
    marsh_pool(s, -34, 38, 0)
    marsh_pool(s, -4, 40, 90, glow=False)
    group(s, 44, -40, 0, [("St_RainBarrel_A", 0, 0), ("St_RainBarrel_B", 6, 4), ("St_RainBarrel_C", -6, 4), ("St_RainOutpost_B", 4, -12, 0)])
    kite_wreck(s, -40, -46, 0)
    dress(s, [("D_BirdBath_A", -2, 44)])
    group(s, 30, 40, 0, [(MARSH[1], 0, 0), ("N_Rock_M_A", 8, 4), (DEAD[1], -8, 6)])
    return finish(s, [(ROCKS, 3, {"spacing": 3})])


def storm_04(spec):
    s = Stage(spec, "Storm_04", theme=SCORCH)
    s.notes = ["Rod Fields: scorched ground; the rod array stands west of the path in a field of rod rows; Rod Falls drops",
               "45 studs off the massif into a channel that runs out under the field. A raised scorch berm (+4) in the north-east."]
    s.raise_rect(5, 0, 7, 1, 4)
    s.steps(5, 2, (0, -1))
    s.stream([(7, 3), (6, 3), (5, 3), (5, 4)])
    s.pool(4, 5, 5, 6)
    base(s, walk((3, 6), (3, 0)), "S", "N", (-24, 38), ("W", 40, 32), (-50, -50, 90), waterfall=("E", -8))
    falls_in(s, "E", -8, note="Rod Falls")
    hero(s, "St_RodArray_A", -30, -4)
    rod_row(s, 22, -50, 12, 0, 3)
    rod_row(s, -44, 30, 12, 0, 3)
    group(s, -42, -40, 0, [("St_TeslaCoil_B", 0, 0, 0), (BOLT[0], 12, 6), (CHARGED[0], -2, 14)])
    pylon_line(s, 48, 20, 0, 18, 2)
    kite_wreck(s, 20, 44, 0)
    for x, z in ((6, 24), (26, 40), (12, 44)):
        s.prop(MARSH[1], x, z, None, solid=False, force=True, y=-1.5, occupy=False)
    group(s, -14, 50, 0, [(CHARGED[2], 0, 0), ("N_Rock_M_A", 8, -4), (CHARGED[0], -8, -2)])
    return finish(s, [(DEAD, 2, {"spacing": 5})], edge=(CHARGED[0], "N_Rock_M_A", CHARGED[2]))


def storm_05(spec):
    s = Stage(spec, "Storm_05", theme=BASE)
    s.notes = ["Gust Gap: a wind channel between two raised ridges (+8 west, +4 east); turbine rows stand on both ridges facing",
               "the same gust, bounce vents in the floor of the gap, the rain outpost on the west ridge."]
    s.raise_rect(0, 0, 1, 7, 8)
    s.raise_rect(6, 0, 7, 3, 4)
    s.steps(5, 2, (1, 0))
    base(s, walk((3, 6), (3, 0)), "S", "N", (22, 38), ("E", -20, 24), (50, -50, 0))
    hero(s, "St_RainOutpost_A", -26, -16, 90)
    storm_outpost(s, (-46, 24), 90, [(-50, -8), (-46, 8), (-52, 34), (-38, 42)], (-38, 12), 90)
    s.func["bouncePads"] = []
    for x, z in [(-16, -28), (16, -4)]:
        s.bounce_pad(x, z, (x, 14, z))
    turbine_row(s, -44, -50, 0, 14, 3, yaw=90)
    turbine_row(s, 54, -50, 0, 14, 3, yaw=90)
    kite_wreck(s, 20, 30, 0)
    group(s, 2, -46, 0, [("D_Windchime_A", 0, 0), (SOCK[1], 10, 4, 0), (ROCKS[0], -8, 2)])
    return finish(s, [(CHARGED, 2, {"spacing": 3}), (ROCKS, 3, {"spacing": 3})])


def storm_06(spec):
    s = Stage(spec, "Storm_06", theme=BASE)
    s.notes = ["Rain Gardens: Rain Falls pours 75 studs off the massif into a channel that runs west across the garden into",
               "the sunken rain garden (-4) round the cloud tree; cloud groves and planters on the terraces either side."]
    s.raise_rect(3, 2, 5, 5, -4)
    s.stream([(7, 1), (6, 1), (5, 1)])
    s.pool(4, 2, 5, 3)
    base(s, walk((3, 6), (1, 6), (1, 0), (3, 0)), "S", "N", (-12, 36), ("W", -10, 30), (-50, -50, 90), waterfall=("E", -40))
    # outer columns would cost 3.7k triangles here (a three-segment drop): spray and foam only
    falls_in(s, "E", -40, role=None, note="Rain Falls", outer=False)
    # (storm5) the upper course at the north-east corner: its end face shared the cell-boundary plane with a massif
    # crown boulder (exterior.chip_massif) that the z-fight solver could not settle; one stud in from the corner
    for pc in s.pieces:
        if pc["kit"].startswith("St_BasaltCliff_16_H32_") and pc["p"][0] > 60 and pc["p"][2] == -56:
            pc["p"][2] = -55
    hero(s, "St_CloudTree_L_A", -20, -18)
    for i, (x, z) in enumerate([(0, 20), (32, 20), (0, -2), (34, 4)]):
        s.prop(["D_Planter_A", "D_Planter_B"][i % 2], x, z, 90, solid=False)
    cloud_grove(s, 44, 44, 0)
    cloud_grove(s, -50, -24, 90, n=1)
    group(s, -44, -44, 0, [("St_RainBarrel_A", 0, 0), ("St_RainBarrel_B", 8, 2), (LAMP[0], -6, 8)])
    group(s, 46, -8, 0, [("St_RainBarrel_A", 0, 0), ("St_RainBarrel_B", 6, 6), (LAMP[1], -4, 10), ("D_Planter_A", 2, -12)])
    group(s, 46, 24, 0, [(CTREE_M[0], 0, 0), ("D_Planter_B", -6, 12)])
    for x, z in ((24, -44), (40, -36), (54, -44)):
        s.prop(MARSH[0], x, z, None, solid=False, force=True, y=-1.5, occupy=False)
    return finish(s, [(FLOWER, 2, {"solid": False})], budget=35500, edge=(LAMP[0], "St_RainBarrel_B", LAMP[1], "N_Rock_M_A"))


def storm_07(spec):
    s = Stage(spec, "Storm_07", theme=CLOUD)
    s.notes = ["Thundercloud Shelf: the whole floor is cloud, one walkable shelf; a sky rock and a cloud bridge span the gap to",
               "the east. Two cloud groves and wisp banks, a raised cloud shelf (+4) in the south-west."]
    s.raise_rect(0, 5, 2, 7, 4)
    base(s, walk((3, 6), (3, 3), (6, 3)), "S", "E", (-30, 36), ("N", 20, 30), (-48, -48, 90))
    hero(s, "K_SkyRock_M_A", -26, -22, 0)
    s.prop("St_CloudBridge_32_A", 30, -30, 0, force=True, col="foot")
    # (v4) the three 23-stud low clouds that stood here vanished against the white floor and took the space the
    # compositions below now use
    cloud_grove(s, 28, 30, 0, n=3)
    cloud_grove(s, -42, -42, 90, n=2)
    s.func["flockNest"] = {"p": [-30, 0, 10]}
    # (v4) placed compositions: a wind row on the west shelf edge, a weather station on the raised shelf, a downed
    # kite by the path corner, crackling pylons along the east leg and sky-rock outcrops by the bridge
    group(s, -44, -4, 0, [(TURB[0], 0, 0, 90), (TURB[0], 0, 13, 90), (TURB[0], 0, -13, 90), (SOCK[0], 8, -24, 90)],
          col="trunk", search=16)
    group(s, 42, 42, 0, [(VANE[1], 0, 0), ("St_RainBarrel_A", -9, 6), ("St_RainBarrel_A", -9, -5), (SOCK[2], -2, -13, 90)], search=16)
    group(s, 8, -26, 0, [(KITE[0], 0, 0, 0), (SOCK[1], -11, -6, 90), ("N_Rock_M_A", 9, 4), (CHARGED[1], -4, 10)], search=16)
    group(s, 24, 16, 0, [("St_Pylon_C", 0, 0, 90), ("St_Pylon_C", 16, 0, 90), (CHARGED[0], 8, 8)], col="trunk", search=16)
    group(s, 42, -18, 0, [(HAIL[1], 0, 0), ("N_Rock_M_B", -8, -8), (WISP[0], -10, 6, 90), (HAIL[2], 4, -11)], search=16)
    group(s, -12, -44, 0, [(CALM[0], 0, 0), ("N_Rock_M_A", 10, 2), (WISP[2], -9, 7)], search=16)
    return finish(s, [(WISP, 4, {"solid": False}), (["K_Cloud_S_A", "K_Cloud_S_C"], 3, {"solid": False}),
                      (CALM, 1, {"spacing": 4})], tufts=False)


def storm_08(spec):
    # half the 32-stud marsh tiles dry flagstone: the wider Marsh Falls needs the translucent-part budget
    s = Stage(spec, "Storm_08", theme=th(**MARSHY))
    s.notes = ["Static Marsh: Marsh Falls drops 65 studs off the massif into the south pool; streams link it to the north pool",
               "across the marsh; a tall rod on the dry hummock, a line of crackling pylons wading through the reeds."]
    s.pool(1, 6, 2, 7)
    s.stream([(3, 6), (4, 6), (5, 6)])
    s.pool(6, 5, 7, 6)
    base(s, walk((0, 3), (6, 3)), "W", "E", (-30, -34), ("N", -20, 32), (50, 44, 270), waterfall=("S", -24))
    falls_in(s, "S", -24, note="Marsh Falls")
    hero(s, "St_LightningRod_L_A", 16, -26, 0)
    dress(s, [("St_StaticPool_A", -8, -34)])
    pylon_line(s, -48, -16, 24, 0, 4, kits=("St_Pylon_C",))
    marsh_pool(s, 40, -54, 0)
    marsh_pool(s, -46, -48, 90, glow=False)
    group(s, 36, 40, 0, [(MARSH[0], 0, 0), (MARSH[1], 8, 6), (DEAD[1], -10, 4)])
    return finish(s, [(MARSH, 4, {"solid": False}), (STEPS, 2, {"solid": False})], edge=(MARSH[0], CHARGED[0], MARSH[1], "N_Rock_M_A"))


def storm_09(spec):
    s = Stage(spec, "Storm_09", theme=SCORCH)
    s.notes = ["Bolt Quarry: a stepped pit (-4, -8) under the summit wall; the path runs along the rim, quarry gear and bolt",
               "stones round the pit, a crane pylon at its lip, bounce pads out."]
    s.raise_rect(2, 4, 5, 6, -4)
    s.raise_rect(3, 5, 4, 6, -8)
    base(s, walk((0, 3), (6, 3)), "W", "E", (-30, -30), ("N", 0, 30), (-50, -50, 90))
    hero(s, "St_SlateSpire_C", -4, -24)
    s.func["bouncePads"] = []
    s.bounce_pad(-44, 34, (-30, 18, 34))
    s.bounce_pad(44, -34, (30, 18, -34))
    group(s, -48, -14, 0, [("D_Crates_A", 0, 0), ("D_Barrels_A", 0, 10), ("D_Wheelbarrow_A", 10, 4), (ROCKS[2], -4, -10)])
    group(s, 0, 42, 0, [(BOLT[0], -10, 0), (BOLT[1], 6, 4), (BOLT[2], -2, 12), ("St_ChargedRockNF_A", 14, 12)], force=False)
    s.prop("St_Pylon_A", 44, 14, 90, col="trunk")
    s.prop("St_Pylon_B", 24, -46, 0, col="trunk")
    kite_wreck(s, 40, 44, 180)
    return finish(s, [(ROCK_L, 2, {"spacing": 3}), (BOULD, 1, {"spacing": 4})])


def storm_10(spec):
    s = Stage(spec, "Storm_10", theme=SCORCH)
    s.notes = ["Anvil Forge: a forge dais (+8) on the north side with stairs; the forge between two tesla coils, anvils",
               "and quench barrels, the outpost below. A rod row guards the dais edge."]
    s.raise_rect(1, 0, 4, 2, 8)
    s.steps(3, 3, (0, -1))
    # (v4) the dais top is calm flagstone (scorch blotches and the turf-topped terrace faces read as noise round the
    # forge); its faces are the columnar slate walls the stage cliffs use, sunk 8 so the tops sit flush
    for i in range(1, 5):
        for j in range(0, 3):
            if not (j == 0 and "N" in s.outer):
                s.set_tile(i, j, "St_Ground_Flags_16_A", s.yaw_at(*s.tile_centre(i, j)), kind="ground")
    base(s, walk((0, 3), (6, 3)), "W", "E", (-34, 34), ("S", 20, 30), (50, 48, 270))
    slate_faces(s)
    hero(s, "St_AnvilForge_A", -10, -22, 0)
    s.prop("St_Anvil_A", 16, -32, 0, col="foot", force=True)
    for x in (-34, 14):
        s.prop("St_TeslaCoil_A", x, -40, 0, col="trunk", force=True, y=8)
    storm_outpost(s, (36, -30), 180, [(26, -20), (42, -18), (32, -42), (46, -34)], (-10, 34), 0, 90)
    # Thunderpaw's Alpha (Config.Stages Storm_10): the open south-east floor (12 Dec: it fell back to the SpawnZone)
    s.func["alphaSpot"] = {"p": [24, 0, 38], "ring": 14}
    s.keep.append((24, 38, 10))
    group(s, -34, 22, 0, [("D_Campfire_A", 0, 0), ("D_Barrels_A", 10, -2), ("D_Crates_B", -12, 6), ("St_Anvil_B", 6, 10, 90)])
    group(s, 30, 22, 0, [("St_RainBarrel_B", 0, 0), ("St_RainBarrel_A", 6, 4), (CHARGED[0], -8, 2)])
    pylon_line(s, -50, -4, 0, 20, 2, kits=("St_Pylon_C",))
    return finish(s, [(LAMP, 2, {"solid": False}), (ROCKS, 2, {"spacing": 3})])


def storm_11(spec):
    # (ext) the exterior lays plain tiles to the rim, so more 32-stud wet tiles (one translucent part each) fit: mix
    # in dry flagstone 32s to stay inside the 30-part transparent budget
    s = Stage(spec, "Storm_11", theme=th(**WET))
    s.notes = ["Downpour Docks: a river comes in from the east rim and widens into the harbour; piers, the mooring mast, crates",
               "and a gangway. The airship hangs over the water; lamp posts line the quay."]
    s.pool(1, 0, 5, 1)
    s.stream([(7, 2), (6, 2), (6, 1)])
    base(s, walk((0, 3), (3, 3), (3, 6)), "W", "S", (-30, 20), ("E", 20, 30), (-50, 48, 90))
    hero(s, "St_MooringMast_A", 8, -18)
    s.prop("St_Gangway_A", -24, -26, 0, force=True, col="foot")
    s.prop("St_Dock_A", 28, -28, 0, force=True, col="foot")
    s.prop("St_AirshipHull_A", -6, -46, 0, force=True, y=14, solid=False)
    s.prop("St_AirshipBalloon_A", -6, -46, 0, force=True, y=26.5, solid=False)
    group(s, -44, -16, 0, [("St_MooringCrates_A", 0, 0), ("St_MooringCrates_B", 10, 2), ("O_Barrel_A", 4, 10)])
    group(s, 40, -12, 0, [("St_MooringCrates_C", 0, 0), ("O_Crate_A", -8, 4), ("O_Barrel_A", 6, 8)])
    for x in (-40, -16, 24, 44):
        s.prop(LAMP[x % 2], x, -8, 0, col="trunk")
    kite_wreck(s, 30, 40, 270)
    group(s, -40, 36, 0, [("St_RainBarrel_A", 0, 0), ("St_RainBarrel_C", 6, 4), (ROCKS[0], -6, 8)])
    return finish(s, [(CHARGED, 2, {"spacing": 3})])


def storm_12(spec):
    s = Stage(spec, "Storm_12", theme=BASE)
    s.notes = ["Wind Turbines: the turbine farm stands on the west flags; rows of small turbines on a raised strip (+4)",
               "in the east face the same wind, kites torn loose are caught among them."]
    s.raise_rect(5, 0, 7, 7, 4)
    s.steps(4, 5, (1, 0))
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -34), ("E", 0, 30), (-50, -50, 90))
    hero(s, "St_TurbineFarm_A", -28, -10, 0)
    turbine_row(s, 30, -22, 0, 16, 4, yaw=0)
    turbine_row(s, 50, -6, 0, 16, 3, yaw=0)
    kite_wreck(s, 26, 46, 0)
    s.prop("O_Windmill_A", 40, -40, 0, force=False, col="foot")
    group(s, -40, 40, 0, [(KITE[2], 0, 0), (VANE[0], 12, 2, 0), (ROCKS[1], -8, -6)])
    return finish(s, [(SOCK, 2, {"spacing": 4}), (CHARGED, 2, {"spacing": 3})])


def storm_13(spec):
    s = Stage(spec, "Storm_13", theme=WET)
    s.notes = ["Lightning Lanes: three lanes (Neon-free) cross the field east to west; a rod array at the head of the west lane,",
               "crackling pylons along the north lane, rod rows on the south lane."]
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -36), ("E", 0, 30), (-50, 48, 90), variant="A")
    hero(s, "St_RodArray_B", -26, 6, 0)
    for z in (-40, 24, 40):
        for i in range(-3, 4):
            x = 16 * i
            if s.free(x, z, 7, pad=0, lim=60):
                s.add(["St_LightningLaneNF_A", "St_LightningLaneNF_B", "St_LightningLaneNF_C"][(i + z) % 3], x, s.h_at(x, z), z, 90, cls="detail")
    pylon_line(s, -44, -50, 22, 0, 5)
    rod_row(s, 18, 30, 12, 0, 3)
    group(s, 40, 4, 0, [("St_TeslaCoil_C", 0, 0, 0), (BOLT[2], -10, 8), (CHARGED[1], 8, 10)])
    return finish(s, [(BOLT, 2, {"spacing": 3})])


def storm_14(spec):
    s = Stage(spec, "Storm_14", theme=BASE)
    s.notes = ["Cyclone Ring: the arena is a shallow bowl (-4); three cyclone rings turn round the tall rod; kites and hail",
               "flung to the rim of the bowl, a raised wind deck (+4) in the south-east with vanes."]
    s.raise_rect(2, 2, 5, 5, -4)
    s.raise_rect(6, 6, 7, 7, 4)
    base(s, walk((3, 0), (3, 6)), "N", "S", (22, -36), ("E", 0, 30), (-50, 48, 90))
    hero(s, "St_LightningRod_L_B", -20, -12, 0)
    for x, z, k in [(-20, -12, "St_CycloneRing_A"), (-34, 28, "St_CycloneRing_B"), (24, 36, "St_CycloneRing_C")]:
        s.prop(k, x, z, 0, solid=False, force=True, y=s.h_at(x, z))
    kite_wreck(s, -46, -42, 0)
    kite_wreck(s, 44, -24, 90)
    group(s, 50, 50, 0, [(VANE[1], 0, 0, 0), (VANE[2], -10, 4, 0), (SOCK[0], 4, -10, 90)])
    group(s, -48, 4, 0, [(HAIL[0], 0, 0), (HAIL[1], 6, 10), (HAIL[2], -4, 18)])
    return finish(s, [(CALM, 1, {"spacing": 3}), (CHARGED, 2, {"spacing": 3})])


def storm_15(spec):
    s = Stage(spec, "Storm_15", theme=CLOUD)
    s.notes = ["Nimbus Terraces: cloud terraces step up (+4, +8) to the outpost on the highest shelf; cloud groves on each step."]
    s.raise_rect(0, 5, 3, 7, 4)
    s.raise_rect(0, 6, 2, 7, 8)
    base(s, walk((3, 0), (3, 3), (0, 3)), "N", "W", (22, -34), ("E", 0, 30), (50, 48, 90))
    hero(s, "St_CloudTree_L_B", -18, -14)
    storm_outpost(s, (-40, 52), 90, [(-46, 28), (-22, 26), (-10, 38), (-10, 54)], (-26, 44), 90, 180)
    cloud_grove(s, 30, -10, 0, n=2)
    cloud_grove(s, -40, -44, 90, n=1)
    return finish(s, [(WISP, 3, {"solid": False}), (CLOUD_M, 2, {"solid": False})], tufts=False, budget=35500)


def storm_16(spec):
    s = Stage(spec, "Storm_16", theme=SCORCH)
    s.notes = ["Volt Ruins: ruined towers on flagged tiers (+4); the wreck of a storm airship lies across the south lawn,",
               "envelope torn on the turf; broken pylons and knife-ridge walls."]
    s.raise_rect(0, 0, 3, 2, 4)
    base(s, walk((6, 3), (3, 3), (3, 0)), "E", "N", (40, -22), ("S", -24, 30), (-50, 48, 0))
    hero(s, "St_RuinTower_C", -20, 20)
    for (x, z, k, y) in [(-30, -34, "St_RuinTower_A", 90), (30, -30, "St_RuinTower_B", 180), (-44, 4, "St_KnifeRidge_B", 90)]:
        s.prop(k, x, z, y, col="foot", force=False)
    s.prop("St_CrashHull_A", 24, 40, 0, col="foot", force=True)
    group(s, 2, 22, 0, [("St_CrashDebris_A", 0, 0, 90), (KITE[2], 34, -4), (ROCKS[0], 14, 2)])
    s.prop("O_RuinArch_A", 14, -14, 0, solid=False)
    s.prop("St_Pylon_B", 48, -4, 90, col="trunk")
    s.prop("St_Pylon_B", -10, -50, 0, col="trunk")
    return finish(s, [(CHARGED, 2, {"spacing": 3}), (ROCK_L, 2, {"spacing": 3})])


def storm_17(spec):
    s = Stage(spec, "Storm_17", theme=BASE)
    s.notes = ["Hailstone Hills: rolling hill blocks (+4, +8) heaped with hail mounds; a sky rock in the lee, a downed kite",
               "and its line across the slope, a pylon on the high hill."]
    s.raise_rect(0, 5, 2, 7, 4)
    s.raise_rect(5, 0, 7, 2, 8)
    s.raise_rect(5, 5, 7, 7, 4)
    base(s, walk((3, 6), (3, 0)), "S", "N", (-30, 34), ("E", -10, 30), (-50, -50, 90))
    hero(s, "K_SkyRock_M_B", -20, -2)
    for cx, cz, y in ((44, -44, 0), (-44, 44, 90), (44, 44, 180)):
        group(s, cx, cz, y, [(HAIL[0], 0, 0), (HAIL[1], 8, 4), (HAIL[2], 2, 10), (HAIL[0], -8, 6)])
    s.prop("St_Pylon_C", 52, -24, 0, col="trunk")
    kite_wreck(s, 20, 16, 0)
    cloud_grove(s, -40, -30, 0, n=2)
    group(s, 26, 2, 0, [("St_TeslaCoil_A", 0, 0, 0), (BOLT[0], -10, 6), (CHARGED[1], 8, 8)])
    group(s, -40, 40, 0, [(BOULD[0], 0, 0), (HAIL[1], 10, -4), (HAIL[2], -8, 8)])
    # (v4) placed compositions fill the open slopes: a wind row on the east hill, hail-struck sky rocks on the west
    # lawn, a weather station on the high hill, a rod row beside the path and a second downed kite on the south-west hill
    # the free pockets at this point hold the verticals the slopes lacked; members reuse kits already on the stage
    # (the unique-mesh cap is reached here) and sit just outside the anchor's footprint
    group(s, 40, 22, 0, [(TURB[0], 0, 0, 90), (TURB[0], 0, 13, 90), (CHARGED[2], -9, 8)], col="trunk", search=16)
    group(s, 24, -38, 0, [(VANE[0], 0, 0), ("St_RainBarrel_A", 9, 6), ("St_RainBarrel_A", 9, -5), (HAIL[1], -6, 10)], search=16)
    group(s, -24, -40, 0, [(ROD_M[0], 0, 0, 0), (ROD_M[0], -10, -2, 0), (BOLT[0], 8, 5)], col="trunk", search=16)
    group(s, -44, -4, 0, [(ROD_M[0], 0, 0, 0), (ROD_M[0], 0, 10, 0), (CHARGED[1], 6, -8)], col="trunk", search=16)
    group(s, 22, 42, 0, [(CALM[1], 0, 0), (HAIL[2], 11, -2), (WISP[2], -9, 6)], search=16)
    group(s, 20, -10, 0, [("St_Pylon_C", 0, 0, 0), (HAIL[0], 0, -10)], col="trunk", search=12)
    return finish(s, [(HAIL, 4, {"spacing": 2.5}), (BOULD, 1, {"spacing": 4}), (["K_Cloud_S_A", "K_Cloud_S_C"], 3, {"solid": False})])


def storm_18(spec):
    s = Stage(spec, "Storm_18", theme=BASE)
    s.notes = ["Eye of the Storm: a calm sunken eye (-4) ringed with calm stones; the observatory stands over it, cloud groves",
               "on the high ground round the rim, the sky clear above."]
    s.raise_rect(2, 2, 5, 5, -4)
    base(s, walk((3, 6), (3, 0)), "S", "N", (30, 36), ("E", -10, 30), (50, -50, 90))
    hero(s, "St_Observatory_A", -22, 20)
    for i, (x, z) in enumerate([(-24, -22), (0, -26), (22, -22), (24, 4), (-2, 22)]):
        s.prop(CALM[i % 3], x, z, 90 * (i % 4), col="foot", force=False, y=-4)
    cloud_grove(s, -44, 44, 0, n=2)
    cloud_grove(s, -46, -40, 180, n=1)
    return finish(s, [(CLOUD_M, 2, {"solid": False}), (WISP, 4, {"solid": False})])


def storm_19(spec):
    s = Stage(spec, "Storm_19", theme=SCORCH)
    s.notes = ["Skyrender Ridge: a long ridge (+8/+12) of knife blades runs north-south; the path climbs round its toe;",
               "crackling pylons step up the ridge, a rod row on the low ground."]
    s.raise_rect(5, 0, 7, 5, 8)
    s.raise_rect(6, 0, 7, 2, 12)
    base(s, walk((3, 6), (3, 3), (0, 3)), "S", "W", (-30, 36), ("N", -20, 32), (-50, -50, 90))
    hero(s, "St_LightningRod_M_B", 22, 20)
    for (x, z, k, y) in [(36, -30, "St_KnifeRidge_A", 90), (44, 6, "St_KnifeRidge_B", 90), (22, -46, "St_KnifeRidge_C", 0)]:
        s.prop(k, x, z, y, col="foot", force=True, y=s.h_at(x, z))
    for x, z in ((52, -52), (52, -20), (40, 30)):
        s.prop("St_Pylon_C", x, z, 0, col="trunk", y=s.h_at(x, z))
    rod_row(s, -44, -30, 0, 14, 3)
    kite_wreck(s, -20, -46, 0)
    return finish(s, [(BOULD, 1, {"spacing": 4}), (ROCK_L, 2, {"spacing": 3}), (DEAD, 2, {"spacing": 5})])


def storm_20(spec):
    """Summit over cells (2,1) and (2,2): origin is the centre of (2,1); (2,2) is z = +64..+192."""
    s = Stage(spec, "Storm_20", theme=BASE)
    s.notes = ["Thunder Anvil: summit plaza under the anvil (the plinth here is a placeholder; Islands.Storm.Landmark is built from the assembly).",
               "Cell (2,2) holds the plaza: outpost, glider pad, Alpha spot; rod arrays and pylons stand guard round it."]
    s.outer = set()
    for i in range(0, 8, 2):
        for j in range(0, 16, 2):
            s.add(s.pick(["St_Ground_Flags_32_A", "St_Ground_Flags_32_B"], -48 + 16 * i, -48 + 16 * j), -48 + 16 * i, -4, -48 + 16 * j,
                  s.yaw_at(-48 + 16 * i, -48 + 16 * j), cls="ground")
    s.slab([0, -2, 64], [128, 4, 256], "ground", "floor, both cells")
    s.add("L_ThunderAnvil_Plinth", 0, 0, 0, 0, cls="landmark", role="setPiece", landmarkAssembly=True)
    s.gate_arch("E")
    s.func["gateIn"] = {"p": [60, 0, 0], "yaw": 90}
    s.prop("O_GliderPad_A", 44, 168, 270, force=True, col="foot")
    s.func["gliderPad"] = {"p": [44, 0, 168], "yaw": 270}
    storm_outpost(s, (-40, 160), 90, [(-48, 98), (-48, 114), (-48, 130), (-48, 146)], (-24, 160), 90, 90)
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
    for k, x, z in ((ROD_M[0], 52, 100), (ROD_M[1], 52, 140), (CHARGED[0], 30, 150), (CHARGED[1], -30, 176)):
        s.prop(k, x, z, 0, solid=False, force=True)
    s.prop("St_RodArray_C", -30, -44, 0, col="foot", force=True)
    for x, z in ((-54, 40), (-54, 84), (54, -40)):
        s.prop("St_Pylon_C", x, z, 0, col="trunk", force=True)
    group(s, 26, -46, 0, [("St_TeslaCoil_A", 0, 0, 0), (BOLT[0], 12, 4), (CHARGED[2], -10, 6)])
    # (storm5) basalt crowns on the summit's rim, set in from the drop and sunk, so the plateau's skyline breaks into
    # columns of varying height instead of the square block the review saw (item 8); kept off the gate, the path, the
    # vista and the props (s.prop checks), with a foot slab each
    crowns = [("W", -56, z) for z in range(-46, 182, 18)] + [("N", x, -56) for x in range(-40, 44, 18)] + \
             [("E", 56, z) for z in range(-46, 182, 18)] + [("S", x, 184) for x in range(-44, 48, 18)]
    for n, (e, x, z) in enumerate(crowns):
        dx, dz = EDGES[e]
        k = f"St_BasaltCrown_{(24, 16)[n % 2]}_{'ABC'[n % 3]}"
        # Stage.free assumes one 128 cell (|x|, |z| <= 52): the summit spans two, so check the rest by hand
        if (any(math.hypot(x - ox, z - oz) < 9 + orr for ox, oz, orr in s.occ + s.keep)
                or any(x + 9 > x0 and x - 9 < x1 and z + 9 > z0 and z - 9 < z1 for x0, z0, x1, z1 in s.rects)
                or s.in_vista(x, z, 9) or not s.kit_ok(k)):
            continue
        s.prop(k, x, z, yaw_for((0, -1), (dx, dz)), col="foot", y=-float(4 + 3 * (n % 3)), r=8, force=True)
    s.scatter(ROCKS + ROCK_L, 6, region=(-52, -52, 52, 52), spacing=3, col="foot")
    s.scatter(WISP + CHARGED, 4, region=(-52, -52, 52, 52), spacing=3, solid=False)
    line_path(s)
    fill2(s, target=0.12, budget=38500)
    s.func["spawnZones"] = [{"p": [40, 0, -34], "size": [28, 12, 28]}, {"p": [40, 0, 40], "size": [28, 12, 28]}, {"p": [0, 0, 110], "size": [60, 12, 40]}]
    s.floor_slabs = lambda: None  # one floor slab for both cells above
    s.finish(s.func["spawnZones"])
    return s


# ---- exterior: storm-struck fragments ---------------------------------------------------------------------------------
# Floating fragments that carry the island's own storm gear, placed where players look at the exterior: under the glide
# in from Glassreach (it arcs in over the south-west corner and lands on Storm_01), in front of the landing, and before
# the tall rim and lobe band under Storm_15 and Storm_16 that faces the hub. The kit's own fragments are random; these
# are set by hand. Island-local; y is the fragment's pivot (the bottom of its grid; the top is flat at the grid height),
# the prop stands 0.5 into the top. All sit 30 or more studs outside the rim and well under the glide curve.
HERO_FRAGMENTS = [
    # (fragment, x, y, z, yaw, prop on top or None, prop yaw)
    ("T_Rock_Fragment_L_B", -72, -58, 694, 0, "St_LightningRod_L_A", 0),
    ("T_Rock_Fragment_M_A", -40, -84, 732, 90, "St_ChargedRockNF_B", 0),
    ("T_Rock_Fragment_S_A", -102, -34, 728, 180, None, 0),
    ("T_Rock_Fragment_L_A", 196, -86, 724, 90, "St_Pylon_C", 0),
    ("T_Rock_Fragment_S_A", 238, -58, 700, 0, None, 0),
    ("T_Rock_Fragment_L_B", 566, -22, 716, 270, "St_LightningRod_M_A", 0),
    ("T_Rock_Fragment_M_B", 620, 6, 698, 0, "St_ChargedRockNF_A", 90),   # (pass 3) out 6: 40 clear of the rim
]


def hero_fragments() -> list[dict]:
    from ..core import meta
    out = []
    for k, x, y, z, yaw, prop, pyaw in HERO_FRAGMENTS:
        top = y + float(meta(k)["footprintStuds"][1])
        out.append({"kit": k, "p": [x, y, z], "yaw": yaw, "solid": False, "role": "underside", "note": "storm-struck fragment"})
        if prop:
            meta(prop)
            out.append({"kit": prop, "p": [x, top - 0.5, z], "yaw": pyaw, "solid": False, "role": "underside",
                        "note": "storm gear on a fragment"})
    return out


def __getattr__(name):
    # cli.build_shell reads ISLAND_EXTRA when it writes _island.json; the shell {pieces} list is merged into the shell
    # by layoutfmt.normalise_island (Persistent, like the rest of the underside)
    if name == "ISLAND_EXTRA":
        return {"shell": {"origin": [0, 0, 0], "pieces": hero_fragments()}}
    raise AttributeError(name)


def crown_massif(s: Stage) -> int:
    """(storm5) Basalt crowns along every massif quarter edge that drops 8 or more: two clusters of columns a side,
    set back 1 to 6 from the edge and sunk 4 to 12, so the flat block tops end in a broken columnar skyline of
    varying height instead of a ruler line (review pass 5 item 8). Returns pieces added."""
    spec, L = s.spec, s.levels
    rng = s.rng

    def level(cell, qi, qj):
        if cell == s.cell:
            return float(L[qi * 4][qj * 4])
        if cell in spec.massif_levels:
            return float(spec.massif_levels[cell][qi * 4][qj * 4])
        return -1e9 if spec.cell_kind(cell) == "outer" else float(spec.cell_floor(cell))

    n = 0
    for qi in (0, 1):
        for qj in (0, 1):
            top = float(L[qi * 4][qj * 4])
            cx, cz = -32 + 64 * qi, -32 + 64 * qj
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                ni, nj = qi + di, qj + dj
                if top - level((s.cell[0] + ni // 2, s.cell[1] + nj // 2), ni % 2, nj % 2) < 8:
                    continue
                yaw = yaw_for((0, -1), (di, dj))
                for t in (float(rng.uniform(-24, -10)), float(rng.uniform(8, 22))):
                    k = f"St_BasaltCrown_{(16, 24)[int(rng.integers(2))]}_{'ABC'[n % 3]}"
                    back = float(rng.uniform(1, 6)) + 6
                    x = cx + di * (32 - back) + (0 if di else t)
                    z = cz + dj * (32 - back) + (0 if dj else t)
                    s.add(k, x, top - float(rng.uniform(4, 12)) - s.floor, z, yaw, cls="massif_chip")
                    n += 1
    return n


def massif(s: Stage):
    """Massif cell: 2 x 2 storm masses (64 studs) at the quarter levels, cliffs up to higher neighbours, then slate
    spires, dead trees and a crackling pylon on the wet slate."""
    th_ = s.theme
    L = s.levels
    for qi in (0, 1):
        for qj in (0, 1):
            top = L[qi * 4][qj * 4]
            hb = th_["massif_border"]["high"]
            k = th_["massif_mass"]["high"][(qi + 2 * qj + s.cell[0]) % 2]
            s.add(k, -32 + 64 * qi, top - hb - s.floor, -32 + 64 * qj, 90 * ((qi * 3 + qj + s.cell[1]) % 4), solid=True, cls="massif")
    # (storm5) the inner walls between massif quarters and up to higher cells: basalt cliffs like the stages'
    s.theme = dict(th_, exterior=WALL_EXT)
    for e in "NSWE":
        s.wall(e)
    rim_rock(s)
    s.theme = th_
    crown_massif(s)
    pool = ["N_Tree_Dead_A", "St_SlateSpire_A", "N_Tree_Dead_B", "St_SlateSpire_C", "N_Rock_L_A", "St_Pylon_C"]
    n = 0
    for _ in range(80):
        if n >= 9:
            break
        x, z = [round(float(v)) for v in s.rng.uniform(-50, 50, 2)]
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
