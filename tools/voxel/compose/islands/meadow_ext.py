#!/usr/bin/env python3
"""Puffmeadow: splice the rock1 exterior into the committed layouts.

The committed Meadow stage files have drifted from islands/meadow.py (hand passes: Meadow_01's view-line tree,
Meadow_09's willow, Meadow_11's fern budget pass, and older wall courses), and the exterior changes how a stage
spends its random numbers, so re-composing would move props in every stage. Instead this script keeps each stage's
interior exactly as it is on disk and swaps only what the exterior owns:
- rim tiles (pieces flagged "rim") become plain 16-stud ground tiles at the same tile, top flush with the floor;
- stage walls (old T_Cliff / T_Terrace wall courses and caps on the cell boundary, or rock walls from an earlier
  run) and their "wall <E>" slabs become the composer's rock walls with turf lips, taken from the recipe composed
  with the exterior theme (walls depend only on the cell, the neighbours and the recipe's wall calls);
- drop-edge parapets go (the lower stage's rock wall carries a lip there), except on the summit (Meadow_20), whose
  parapets are hand placed;
- _island.json is rebuilt by the shell with the exterior (its only drift was the massif wall courses), then the turf
  lips take the palette of the stage cell they belong to (the lip matches that stage's grass) while every rock piece
  (rim and wall cliffs, corners, step caps, lobes, core, extras) stays in the island palette Meadow_A, and the Puff
  Bridge gets a clear 16-stud opening in the lip;
- terrace banks move out to meet the tile above them (compose/banks.py, pass 7), then the open piece sides a player
  could see through get seals (compose/seal.py; they live in _island.json);
- z-fighting is settled island-wide (zfight.fix_island), then every stage is validated.

Idempotent: run it again after a kit or recipe change.

  python3 tools/voxel/compose/islands/meadow_ext.py [--no-validate]
  python3 tools/voxel/compose/islands/meadow_ext.py --rim-only    # (silhouette3) only the rim footprint in
                                                                  # _island.json; stages and the rest untouched
"""
from __future__ import annotations

import json
import math
import os
import subprocess
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

VOXEL = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, VOXEL)

from compose import exterior  # noqa: E402
from compose.cli import build_shell, load_island, validate  # noqa: E402
from compose.core import LIMITS, foot, meta, piece_stats  # noqa: E402
from compose.core import yaw_for, yaw_two  # noqa: E402
from compose.spec import CELL, EDGES, HALF  # noqa: E402
import zfight  # noqa: E402

OLD_WALL = ("T_Cliff_", "T_Terrace")      # wall courses and caps from the pre-exterior composer
TURF = ("T_Rock_Lip", "T_Ground_")       # lips, LipOut, LipIn and ledge turf: the only exterior pieces in area palettes
BRIDGE = (368.0, 640.0)                   # Puff Bridge meets Meadow_01's south rim here (island-local x, z)
BRIDGE_GAP = (360.0, 376.0)               # lip opening along x (the bridge deck is 10 wide)


def strip_nudge(p: dict) -> dict:
    n = p.pop("nudge", None)
    if n:
        p["p"] = [round(v - d, 3) for v, d in zip(p["p"], n)]
    return p


def on_boundary(p: dict) -> bool:
    x, z = p["p"][0], p["p"][2]
    return max(abs(x), abs(z)) >= 57.5 and max(abs(x), abs(z)) <= 70


def is_wall(p: dict) -> bool:
    k = p["kit"]
    if k.startswith("T_Rock_"):
        return p.get("class") == "border"
    return (p.get("class") == "border" and not p.get("terrace") and k.startswith(OLD_WALL) and on_boundary(p))


def compose_walls(mod, spec, sid: str, widths=None) -> dict:
    """The recipe composed with the exterior (only its rock walls and wall slabs are used)."""
    ext = spec.params["theme"]["exterior"]
    keep = ext.get("wall_widths")
    if widths:
        ext["wall_widths"] = widths
    try:
        return getattr(mod, sid.lower())(spec).to_json()
    finally:
        ext["wall_widths"] = keep


# props that sat in the rim jut zone (0 to 8 studs outside an outer edge), moved for the rock cliffs: {stage: [(kit,
# position before, position after, why)]}, stage-local; matched on the kit and either position, so it is idempotent
MOVES = {
    "Meadow_09": [("D_SkyJetty_A", (30, 0, -58), (30, 0, -66),
                   "out 8 so the deck reaches 10 past the face plane, over the lip and clear of the buttresses")],
    "Meadow_14": [("T_Waterfall_8x32_A", (66, -64, 40), (73, -64, 40),
                   "the lower rim fall clears the lobe ledge (6 past the plane) instead of running behind it"),
                  ("T_Waterfall_8x32_C", (66, -96, 40), (73, -96, 40), "with it (the tapered fall end, ground3)")],
}


def move_props(sid, pieces) -> int:
    n = 0
    for k, a, b, _why in MOVES.get(sid, []):
        for p in pieces:
            if p["kit"] == k and any(max(abs(u - v) for u, v in zip(p["p"], q)) < 0.2 for q in (a, b)):
                p["p"] = [float(v) for v in b]
                n += 1
    return n


# stages whose recipes changed in pass 3 (14 Dec): taken whole from the recipe. Every stage on disk on main c46decd7
# equalled its recipe (pieces, slabs and functional), so this moves nothing the recipe did not change.
RECOMPOSE = {"Meadow_15", "Meadow_16", "Meadow_19", "Meadow_20"}


def splice_stage(mod, spec, sid: str, widths=None) -> dict:
    path = spec.layout_path(sid)
    cur = json.load(open(path))
    gen = compose_walls(mod, spec, sid, widths)
    if sid in RECOMPOSE:
        cur = json.loads(json.dumps(gen))
    th = merged_theme(spec)
    out, n_rim, n_wall, n_par = [], 0, 0, 0
    for p in cur["pieces"]:
        p = strip_nudge(dict(p))
        if p.get("stepFrom"):
            p["p"] = p.pop("stepFrom")  # a fall step_wall moved on an earlier run: from where it was, again
        if p.get("rim"):
            # rim tile (pivot 14 below the tile top) -> plain tile (pivot 4 below)
            x, y, z = p["p"]
            top = y + 14
            pool = th["ground_flat"]
            h = int(abs(x) * 7 + abs(z) * 13) % 97
            out.append({"kit": pool[h % len(pool)], "p": [x, top - 4, z], "yaw": 90 * (h % 4), "solid": False,
                        "class": "ground"})
            n_rim += 1
            continue
        if is_wall(p):
            n_wall += 1
            continue
        if p.get("note") in PASS3_NOTES:
            continue  # added by post_stage on an earlier run: it adds them again
        if sid != "Meadow_20" and p.get("class") == "border" and p["kit"].startswith("T_Rim_Parapet"):
            n_par += 1
            continue
        out.append(p)
    n_moved = move_props(sid, out)
    rock = [strip_nudge(dict(p)) for p in gen["pieces"] if p["kit"].startswith("T_Rock_")]
    out += rock
    slabs = [s for s in cur.get("collisionSlabs", []) if not str(s.get("note", "")).startswith("wall ")]
    slabs += [s for s in gen["collisionSlabs"] if str(s.get("note", "")).startswith("wall ")]
    cur["pieces"], cur["collisionSlabs"] = out, slabs
    post_stage(spec, sid, cur)
    # palettes, after post_stage has stepped the walls: a turf lip or ledge tile takes the palette of the cell it lies in
    # (a wall's top lip is 1 stud into the higher cell), every rock piece the island rock palette, so walls and the
    # shell's rim read as one rock mass and only the turf changes colour between areas
    o = spec.stage_origin(sid)
    rock_pal = spec.params.get("massif_palette")
    for p in cur["pieces"]:
        k = p["kit"]
        if not ((k.startswith("T_Rock_") and p.get("class") == "border") or p.get("note") == "wall ledge turf"):
            continue
        p.pop("palette", None)
        if k.startswith(TURF):
            pal = cell_palette(spec, o[0] + p["p"][0], o[2] + p["p"][2])
            if pal and pal != cur["palette"]:
                p["palette"] = pal
        elif rock_pal and rock_pal != cur["palette"]:
            p["palette"] = rock_pal
    # (pass 7) terrace banks meet the tile above them, as the composer now writes them (compose/banks.py)
    from compose.banks import shift_terraces
    n_shift = shift_terraces(cur["pieces"], cur.setdefault("collisionSlabs", []))
    out = cur["pieces"]
    with open(path, "w") as fh:
        json.dump(cur, fh, indent=1)
        fh.write("\n")
    return {"rim": n_rim, "oldWall": n_wall, "parapets": n_par, "rock": len(rock), "moved": n_moved, "banks": n_shift,
            "unique": piece_stats(out)["unique"]}


# ledge dressing in the stage files (stage-local, on the stepped rim's turf ledge or the SETBACK ledge): (kit, x, z,
# yaw); y comes from the ledge. Low bushes and small trees only: nothing may rise into the sight line to Sugar Shelf.
LEDGE_DRESS = {
    # Meadow_01: the SETBACK ledge over Burrow Green (x 64 to 80, 42 up)
    "Meadow_01": [("N_Bush_L_A", 73, -46, 0), ("N_Tree_Puff_S_A", 72, -20, 90), ("N_Bush_M_B", 71, 2, 180),
                  ("N_Tree_Puff_S_A", 72, 28, 0), ("N_Bush_M_A", 71, 50, 270)],
    # (pass 5) the south ledges of Meadow_16 and Meadow_15 are dressed by south_ledge_dress(); the cove's north face
    # ledge and Meadow_15's east rim ledge keep these
    "Meadow_15": [("N_Bush_M_A", 26, 8, 270), ("N_Bush_M_A", 72, -40, 90)],
}


def setback_01(spec, cur) -> None:
    """Meadow_01's east wall (75 up to Meadow_16): the H48 course stays on the cell edge with a lip on top (the ledge,
    Meadow_01 floor + 42), the H32 course and its lip move SETBACK into Meadow_16 (its west tile column is gone), a
    16-wide H32 closes the ledge's north end under Meadow_16's wall to Meadow_17, turf tiles floor the ledge. Slabs:
    the ledge (x 56 to 64 + SETBACK, up to 42) and the upper course (8 deep behind its new face plane)."""
    add = []
    v = None
    for p in cur["pieces"]:
        k = p["kit"]
        if not k.startswith("T_Rock_") or p.get("class") != "border" or p["yaw"] != 90 or p["p"][0] < 62:
            continue
        if k.startswith("T_Rock_Cliff_") and "_H32_" in k and abs(p["p"][1] - 42) < 1:
            p["p"][0] += SETBACK
        elif k.startswith("T_Rock_Lip_") and abs(p["p"][1] - 70) < 1:
            p["p"][0] += SETBACK
        elif k.startswith("T_Rock_Cliff_") and "_H48_" in k:
            w, v = int(foot(k)[0]), k[-1]
            add.append({"kit": f"T_Rock_Lip_{w}_{v}", "p": [65.0, 42.5 - exterior.LIP_DROP, p["p"][2]], "yaw": 90,
                        "solid": False, "class": "border"})
    if v is None:
        return
    add.append({"kit": f"T_Rock_Cliff_16_H32_{v}", "p": [64.0 + SETBACK / 2, 42.0, -66.0], "yaw": 180, "solid": False,
                "class": "border", "note": "closes the ledge's north end under Meadow_16's wall to Meadow_17"})
    for n, z in enumerate(range(-56, 57, 16)):
        add.append({"kit": ("T_Ground_Flat_C", "T_Ground_Flat_D")[n % 2], "p": [64.0 + SETBACK / 2, 42.5 - 4, float(z)],
                    "yaw": 90 * (n % 4), "solid": False, "class": "ground", "note": "wall ledge turf"})
    o = spec.stage_origin("Meadow_01")
    for p in add:
        if p["kit"].startswith(TURF):
            pal = cell_palette(spec, o[0] + p["p"][0] + (2 if p["kit"].startswith("T_Rock_Lip") else 0), o[2] + p["p"][2])
            if pal and pal != cur["palette"]:
                p["palette"] = pal
    cur["pieces"] += add
    cur["collisionSlabs"] = [s for s in cur["collisionSlabs"] if s.get("note") != "wall E"]
    cur["collisionSlabs"] += [
        {"tag": "ground", "c": [60.0 + SETBACK / 2, 21.0, 0.0], "s": [8.0 + SETBACK, 42.0, 128.0], "note": "wall E (ledge)"},
        {"tag": "ground", "c": [68.0 + SETBACK, 58.5, 0.0], "s": [8.0, 33.0, 128.0], "note": "wall E (upper course)"}]


PASS3_NOTES = {"ledge dressing (pass 3)", "wall ledge turf"}


def ledge_y(spec, sid, x, z) -> float:
    """Stage-local walk level of the ledge at (x, z) for LEDGE_DRESS."""
    if sid == "Meadow_01":
        return 42.0
    f = spec.floor(sid)
    o = spec.stage_origin(sid)
    # (pass 5) the ledge height varies per 32 block of the run: the cove's north face runs along x, the east rim along z
    a = o[0] + x if abs(z) < 32 else o[2] + z
    return (f - 0.5 - 48 + low_of(a) + 0.5) - f


# trees on the hub-facing ledges (pass 5): per stepped block of the south runs, alternately a tree and a bush, a tree on
# every block of 24 or more lower course (its ledge is the lower, so the tree reads against the upper course)
# per stage, only kits the stage already places (its unique-mesh budget is at the limit)
LEDGE_POOLS = {"Meadow_16": (("N_Tree_Puff_M_A", "N_Tree_Blossom_M_A"), ("N_Bush_S_A",)),
               "Meadow_15": (("N_Tree_Blossom_M_A", "N_Tree_Puff_M_B"), ("N_Bush_M_A", "N_Bramble_Berry_A"))}


def south_ledge_dress(spec):
    """{stage: [(kit, island x, y, z, yaw)]} on the ledges of the stepped south runs (Meadow_16, Meadow_15)."""
    out = {}
    runs = [(384 + SETBACK + 16, 512, spec.floor("Meadow_16")), (512, COVE[0] - 16, spec.floor("Meadow_15"))]
    n = 0
    for a0, a1, f in runs:
        for lo, hi, w, tp, ledge, low in stepped_segments(a0, a1, 640, (0, 1), f, south_drop):
            n += 1
            x = (lo + hi) / 2 + ((n * 5) % 7 - 3)
            sid = "Meadow_16" if x < 512 else "Meadow_15"
            trees_, bushes_ = LEDGE_POOLS[sid]
            if w >= 32 and (low <= 24 or n % 2 == 0):
                k = trees_[n % len(trees_)]
            else:
                k = bushes_[n % len(bushes_)]
            out.setdefault(sid, []).append((k, x, ledge, 640 + STEP / 2, 90 * (n % 4)))
    return out


# Meadow_16's south fall (pass 5): over the upper course of the 16-low block at x 464..480 onto its ledge, then down
# the lower course and on into the cloud, ending in the tapered end and a mist cloud
def south_fall(spec):
    f = spec.floor("Meadow_16")
    for lo, hi, w, tp, ledge, low in stepped_segments(384 + SETBACK + 16, 512, 640, (0, 1), f, south_drop):
        if low == 16 and w == 32:
            x = (lo + hi) / 2
            pcs = [("T_Waterfall_8x32_A", x, ledge, 640 + 4)]
            y = ledge - 32
            for k in ("T_Waterfall_8x32_A", "T_Waterfall_8x32_A", "T_Waterfall_8x32_C"):
                pcs.append((k, x, y, 640 + STEP + 4))
                y -= 32
            return pcs
    return []


# (pass 6, review item 2) a second fall down the east flank, from Meadow_14's rim at z 424 (stage-local z -24)
EAST_FALL = [("T_Waterfall_8x32_A", 66, -32, -24), ("T_Waterfall_8x32_B", 66, -64, -24),
             ("T_Waterfall_8x32_A", 73, -96, -24), ("T_Waterfall_8x32_C", 73, -128, -24)]


def post_stage(spec, sid, cur) -> None:
    if sid == "Meadow_01":
        setback_01(spec, cur)
    if sid == "Meadow_06":
        # the forward step's buttresses reach x 48: the chest steps 4 in (piece, functional entry and its slab)
        for p in cur["pieces"]:
            if p.get("role") == "chest" and abs(p["p"][0] - 48) < 0.2:
                p["p"][0] = 44.0
        ch = cur["functional"].get("chest")
        if ch and abs(ch["p"][0] - 48) < 0.2:
            ch["p"][0] = 44
        for sl in cur["collisionSlabs"]:
            if sl.get("note") == "chest" and abs(sl["c"][0] - 48) < 0.2:
                sl["c"][0] = 44.0
    for (wsid, e), (mode, S) in WALL_STEPS.items():
        if wsid == sid:
            step_wall(cur["pieces"], cur["collisionSlabs"], 0.0, 0.0, e, mode, S)
    o = spec.stage_origin(sid)
    for k, x, y, z, yaw in south_ledge_dress(spec).get(sid, []):
        cur["pieces"].append({"kit": k, "p": [float(x - o[0]), float(y - o[1]), float(z - o[2])], "yaw": yaw,
                              "solid": False, "class": "detail", "note": "ledge dressing (pass 3)"})
    if sid == "Meadow_16":
        for k, x, y, z in south_fall(spec):
            cur["pieces"].append({"kit": k, "p": [float(x - o[0]), float(y - o[1]), float(z - o[2])], "yaw": 180,
                                  "solid": False, "class": "border", "note": "ledge dressing (pass 3)"})
    if sid == "Meadow_14":
        for k, x, y, z in EAST_FALL:
            cur["pieces"].append({"kit": k, "p": [float(x), float(y), float(z)], "yaw": 270, "solid": False,
                                  "class": "border", "note": "ledge dressing (pass 3)"})
    for k, x, z, yaw in LEDGE_DRESS.get(sid, []):
        cur["pieces"].append({"kit": k, "p": [float(x), ledge_y(spec, sid, x, z), float(z)], "yaw": yaw, "solid": False,
                              "class": "detail", "note": "ledge dressing (pass 3)"})


# ---- pass 3b (14 Dec): the other tall walls ---------------------------------------------------------------------------
# Every wall over 40 studs between two cells becomes two steps with a turf ledge between:
# - "back": the upper courses stand STEP studs back inside the higher stage (its recipe leaves that strip without
#   ground: Meadow_19's north and east rows, Meadow_20's north row);
# - "forward": the lower courses stand STEP studs out into the lower cell (Meadow_06, whose higher neighbour is a massif
#   cell; and the massif walls themselves, whose lower cell is massif rock and wood).
# (lower stage, edge): (mode, step); massif walls: (massif cell, edge): step, always forward.
WALL_STEPS = {
    ("Meadow_06", "E"): ("forward", 8),
    ("Meadow_09", "S"): ("back", 16),
    ("Meadow_10", "S"): ("back", 16),
    ("Meadow_12", "W"): ("back", 16),
}
MASSIF_STEPS = {((2, 3), "N"): 16, ((2, 3), "E"): 16, ((1, 2), "E"): 16, ((1, 1), "E"): 16}
COURSES = (48, 32, 24, 16, 8)


def split_courses(T: float) -> tuple[list[int], list[int]]:
    """A wall T studs tall in two parts: the lower about 55% of it, each part one or two course heights."""
    def combos(h):
        out = [[c] for c in COURSES if c == h]
        out += [[a, b] for a in COURSES for b in COURSES if a >= b and a + b == h]
        return out
    best = None
    for low in range(8, int(T) - 7, 8):
        lc, uc = combos(low), combos(int(T) - low)
        if not lc or not uc:
            continue
        key = (len(lc[0]) + len(uc[0]), abs(low - 0.55 * T))
        if best is None or key < best[0]:
            best = (key, lc[0], uc[0])
    return best[1], best[2]


MID = 48   # only the middle of a wall steps (|along| < MID): its 16-stud ends keep the full-height face at the cell edge,
           # so the cell corners, where three or four walls meet, stay as they were; short return faces close the step


def step_wall(pieces, slabs, ox, oz, e, mode, S, role=None, cls="border"):
    """Re-lay the rock wall on edge e of the (lower) cell centred at (ox, oz) as two steps over its middle 96 studs.
    pieces/slabs are edited in place (slabs None: massif walls have no layout collision). Returns pieces added."""
    import numpy as np
    dx, dz = EDGES[e]
    wyaw = yaw_for((0, -1), (-dx, -dz))

    def na(p):
        x, z = p["p"][0] - ox, p["p"][2] - oz
        return x * dx + z * dz, (z if dx else x)

    def xz(n, a):
        return (ox + n * dx + (0 if dx else a), oz + n * dz + (a if dx else 0))

    wall, rest = [], []
    for p in pieces:
        n, a = na(p)
        if (p["kit"].startswith(("T_Rock_Cliff_", "T_Rock_Lip_")) and p["yaw"] == wyaw and 60 <= n <= 70
                and abs(a) <= HALF + 0.5):
            wall.append(strip_nudge(dict(p)))
        else:
            rest.append(p)
    cliffs = [p for p in wall if p["kit"].startswith("T_Rock_Cliff_")]
    if not cliffs:
        return 0
    base = min(p["p"][1] for p in cliffs)
    top = max(p["p"][1] + foot(p["kit"])[1] for p in cliffs)
    lip_y = max(p["p"][1] for p in wall if p["kit"].startswith("T_Rock_Lip_"))
    v = cliffs[0]["kit"][-1]
    # the wall's coverage along the edge (bottom course), gaps (fall slots) kept
    iv = sorted((na(p)[1] - foot(p["kit"])[0] / 2, na(p)[1] + foot(p["kit"])[0] / 2) for p in cliffs
                if abs(p["p"][1] - base) < 0.3)
    runs = []
    for lo, hi in iv:
        if runs and lo <= runs[-1][1] + 0.5:
            runs[-1][1] = max(runs[-1][1], hi)
        else:
            runs.append([lo, hi])
    low, up = split_courses(top - base)
    ledge = base + sum(low) + 1.0                   # walk level of the ledge (course tops sit 1 under a floor)
    extra = {"role": role} if role else {"class": cls}
    add = []
    rng = np.random.default_rng(int(abs(ox * 7 + oz * 13 + dx * 3 + dz)) + 17)
    pick = exterior.NoRepeat(rng)
    ext = dict(exterior.BASE, variants=[v])

    def put(k, n, y, a, yaw=wyaw, **kw):
        x, z = xz(n, a)
        add.append(dict({"kit": k, "p": [round(x, 3), round(y * 2) / 2, round(z, 3)], "yaw": yaw, "solid": False},
                        **extra, **kw))

    def lay(a0, a1, n_lo, n_hi, tiles):
        a = a0
        for w, _v in exterior.partition(int(round(a1 - a0)), ext, pick, {64: 0.6, 32: 0.4}):
            mid = a + w / 2
            y = base
            for h in low:
                put(f"T_Rock_Cliff_{w}_H{h}_{v}", n_lo, y, mid)
                y += h
            for h in up:
                put(f"T_Rock_Cliff_{w}_H{h}_{v}", n_hi, y, mid)
                y += h
            put(f"T_Rock_Lip_{w}_{v}", n_hi - 1, lip_y, mid)
            if tiles:
                put(f"T_Rock_Lip_{w}_{v}", n_lo - 1, ledge - exterior.LIP_DROP, mid)
                for t in range(w // 16):
                    at = a + 8 + 16 * t
                    h_ = int(abs(at * 7 + ox * 3 + oz)) % 4
                    # one 16-deep tile row whose outer edge is the lower step's face plane (a narrower step buries the
                    # tile's back half in the upper course)
                    nt = 64 + S - 8 if mode == "back" else 64 - S + 8
                    put(("T_Ground_Flat_C", "T_Ground_Flat_D")[h_ % 2], nt, ledge - 4, at, 90 * h_,
                        note="wall ledge turf")
            a += w

    n_low = 66 - (S if mode == "forward" else 0)
    n_up = 66 + (S if mode == "back" else 0)
    stepped = []
    for lo, hi in runs:
        # a run that ends inside the middle (a fall slot) keeps 16 full-height studs beside the slot
        m0 = max(lo + 16, -MID) if lo > -HALF + 0.5 else -MID
        m1 = min(hi - 16, MID) if hi < HALF - 0.5 else MID
        for a0, a1, mid in ((lo, m0, False), (m0, m1, True), (m1, hi, False)):
            if a1 - a0 < 7.9:
                continue
            if mid:
                lay(a0, a1, n_low, n_up, True)
                stepped.append((a0, a1))
            else:
                lay(a0, a1, 66, 66, False)
    # ledge dressing: two low plants per stepped stretch (nothing tall: the ledges are seen from below)
    dk = ("N_Bush_M_A", "N_Bush_M_B", "N_Tree_Puff_S_A") if S >= 16 else ("N_Bush_S_A", "N_Bush_S_B")
    for i_, (a0, a1) in enumerate(stepped):
        for t, frac in enumerate((0.3, 0.72)):
            at = a0 + (a1 - a0) * frac + (int(abs(ox + oz + 31 * t)) % 7 - 3)
            k = dk[(i_ + t + int(abs(ox * 3 + oz))) % len(dk)]
            nd = 64 + S / 2 if mode == "back" else 64 - S / 2
            x, z = xz(nd, at)
            add.append(dict({"kit": k, "p": [round(x), ledge, round(z)], "yaw": 90 * ((t + i_) % 4), "solid": False,
                             "note": "ledge dressing (pass 3)"}, **({"role": role} if role else {"class": "detail"})))
    # return faces where a stepped part meets a full-height end: 16 long, across the step, facing away from the end
    for a0, a1 in stepped:
        for at, sgn in ((a0, 1), (a1, -1)):
            if not any(lo - 0.5 <= at - sgn * 8 <= hi + 0.5 for lo, hi in runs):
                continue                                   # a slot or the run's own end: nothing to close
            # back: the recess's side faces its middle; forward: the step's side faces away from its middle
            fs = sgn if mode == "back" else -sgn
            face = (fs, 0) if not dx else (0, fs)
            ryaw = yaw_for((0, -1), face)
            if mode == "back":
                hs, y0, n0 = up, ledge - 1, 64           # the recess side, from the ledge up, in the higher cell
            else:
                hs, y0, n0 = low, base, 64 - S           # the step's side, from the foot up, in the lower cell
            nc = n0 + S / 2
            pa = at - fs * 2                               # pivot 2 behind the face plane at `at`
            x, z = xz(nc, pa)
            y = y0
            for h in hs:
                add.append(dict({"kit": f"T_Rock_Cliff_16_H{h}_{v}", "p": [round(x, 3), y, round(z, 3)], "yaw": ryaw,
                                 "solid": False}, **extra))
                y += h
            if mode == "back":
                x, z = xz(nc, at - fs * 1)
                add.append(dict({"kit": f"T_Rock_Lip_16_{v}", "p": [round(x, 3), lip_y, round(z, 3)], "yaw": ryaw,
                                 "solid": False}, **extra))
    # falls on the stepped part: what hangs below the ledge stands in front of the lower step (forward), what is above
    # it falls from the recessed top (back)
    for p in rest:
        n, a = na(p)
        if p["kit"].startswith("T_Waterfall") and 54 <= n <= 66 and any(a0 + 4 <= a <= a1 - 4 for a0, a1 in stepped):
            strip_nudge(p)
            if (mode == "forward" and p["p"][1] + 16 < ledge) or (mode == "back" and p["p"][1] + 16 >= ledge):
                p.setdefault("stepFrom", list(p["p"]))
                p["p"][0], p["p"][2] = xz(n + (S if mode == "back" else -S), a)
    if mode == "forward":
        keep = []
        for p in rest:
            n, a = na(p)
            r = max(foot(p["kit"])[0], foot(p["kit"])[2]) / 2
            prop = p.get("role") in (None, "massif") and (
                p.get("class") in ("L", "M", "S", "XL", "detail")
                or p["kit"].startswith(("N_Tree", "N_Bush", "N_Rock", "N_Sunflower", "N_Flower", "F_Fence")))
            if prop and n + r > 64 - S - 8 and n - r < 64 and any(a0 - r < a < a1 + r for a0, a1 in stepped):
                if slabs is not None:
                    slabs[:] = [sl for sl in slabs if not (sl.get("note") == p["kit"] and "c" in sl
                                and abs(sl["c"][0] - p["p"][0]) < 0.6 and abs(sl["c"][2] - p["p"][2]) < 0.6)]
                continue
            keep.append(p)
        rest = keep
    pieces[:] = rest + add
    if slabs is not None:
        old = [sl for sl in slabs if sl.get("note") == f"wall {e}"]
        slabs[:] = [sl for sl in slabs if sl.get("note") != f"wall {e}"]
        for sl in old:
            c, sz = sl["c"], sl["s"]
            y0, y1 = c[1] - sz[1] / 2, c[1] + sz[1] / 2
            ac, al = (c[2], sz[2]) if dx else (c[0], sz[0])
            A0, A1 = ac - al / 2, ac + al / 2

            def box(n0, n1, a0, a1, ya, yb, note):
                if a1 - a0 < 0.5 or yb - ya < 0.5:
                    return
                nc, nl, acc = (n0 + n1) / 2, n1 - n0, (a0 + a1) / 2
                cx, cz = (nc * dx, acc) if dx else (acc, nc * dz)
                s_ = [nl, yb - ya, a1 - a0] if dx else [a1 - a0, yb - ya, nl]
                slabs.append({"tag": "ground", "c": [round(cx, 2), round((ya + yb) / 2, 2), round(cz, 2)],
                              "s": [round(q, 2) for q in s_], "note": note})
            m0, m1 = max(A0, -MID), min(A1, MID)
            box(56, 64, A0, min(A1, -MID), y0, y1, f"wall {e}")
            box(56, 64, max(A0, MID), A1, y0, y1, f"wall {e}")
            if mode == "back":
                box(56, 64 + S, m0, m1, y0, ledge, f"wall {e} (ledge)")
                box(56 + S, 64 + S, m0, m1, ledge, y1, f"wall {e} (upper step)")
            else:
                box(64 - S - 8, 64, m0, m1, y0, ledge, f"wall {e} (lower step)")
                box(56, 64, m0, m1, ledge, y1, f"wall {e} (upper)")
    return len(add)


def step_massif_walls(spec, sh) -> int:
    n = 0
    for (cell, e), S in MASSIF_STEPS.items():
        ox, oz = cell[0] * CELL + HALF, cell[1] * CELL + HALF
        mine = [p for p in sh.pieces if p.get("role") == "massif"
                and abs(p["p"][0] - ox) <= HALF + 8 and abs(p["p"][2] - oz) <= HALF + 8]
        others = [p for p in sh.pieces if not any(p is q for q in mine)]
        n += step_wall(mine, None, ox, oz, e, "forward", S, role="massif")
        sh.pieces = others + mine
    return n


def merged_theme(spec):
    from compose.theme import merged
    return merged(spec.params.get("theme"))


def cell_palette(spec, x, z):
    """Palette of the stage or massif cell holding an island point (massif cells: the massif palette)."""
    c = (int(x // CELL), int(z // CELL))
    if c in spec.massif_levels:
        return spec.params.get("massif_palette")
    sid = spec.by_cell.get(c)
    return spec.stage(sid)["palette"] if sid else None


def pal_of_cell(spec, x, z):
    c = (min(max(int(x // CELL), 0), 4), min(max(int(z // CELL), 0), 4))
    sid = spec.by_cell.get(c)
    return spec.stage(sid)["palette"] if sid else None


LEDGE_EVERY = 0  # (pass 3: off) roots on the cliff-lobe ledge of every Nth tall rim cliff; the stepped rims carry turf ledges


def ledge_hangs(sh) -> list[dict]:
    """Roots hanging from the ledge where a tall rim cliff meets its lobe (the lobe's top bulges 6 studs past the face
    plane), so the cliff and lobe faces under the high cells (floor 40 and up) do not read as one flat band of
    strata."""
    import numpy as np
    from compose.core import rot
    from compose.shell import piece
    out, n = [], 0
    for p in list(sh.pieces):
        k = p["kit"]
        if p.get("role") != "bluff" or not k.startswith("T_Rock_Cliff_") or "_H48_" not in k or foot(k)[0] < 32:
            continue
        n += 1
        if n % LEDGE_EVERY:
            continue
        o = rot(p["yaw"]) @ np.array([0.0, 0.0, -1.0])
        al = np.array([-o[2], 0.0, o[0]])
        hk = ("T_Rock_HangRoots_A", "T_Rock_HangRoots_B")[n // LEDGE_EVERY % 2]
        off = ((n * 37) % 17 - 8) * (foot(k)[0] - 16) / 32
        q = np.array(p["p"], float) + o * (2 + 7) + al * off
        out.append(piece(hk, q[0], p["p"][1] + 1 - exterior.grid_h(hk), q[2], p["yaw"], "underside"))
    return out


LIP_BREAK = 3   # (pass 5, review item 8) every 3rd straight rim lip goes (pass 6: and every 2nd: about 2 in 3)


def break_rim_lips(pieces) -> list:
    """Drop every LIP_BREAK-th straight rim lip (by position, so reruns agree) outside the stepped south-east rim and
    the Puff Bridge: the turf then ends at the cliff top there, and the raised green border reads as broken turf."""
    out = []
    for p in pieces:
        k = p["kit"]
        if p.get("role") == "bluff" and k.startswith("T_Rock_Lip_") and not k.startswith(("T_Rock_LipOut", "T_Rock_LipIn")):
            x, z = p["p"][0], p["p"][2]
            se = (z > 600 and x >= 384) or (x > 600 and z >= 512)
            bridge = z > 600 and 320 < x < 420
            hsh = (int(round(x)) * 7 + int(round(z)) * 13) // 8
            if not se and not bridge and (hsh % LIP_BREAK == 0 or hsh % 2 == 0):
                continue
        out.append(p)
    return out


# (pass 5, review item 10) mist clouds round the tapered ends of the falls seen from the hub and Sugar Shelf, island-
# local; shell pieces (role underside, drawn with the far mesh, not baked into it)
MISTS: list = []   # (meadow5c) the three mist clouds read as solid voxel clouds stuck to the cliff in Studio: gone


def finish_shell(spec, sh):
    """Step caps, ledge roots and hero fragments; per-cell palettes on the turf lips only (all rock, the lobes, core
    and extras stay in the island palette, Meadow_A, so the rock reads as one island); the Puff Bridge opening in the
    lip."""
    from compose.shell import piece
    ext = exterior.ext_of(merged_theme(spec))
    sh.pieces += step_caps(spec, ext)
    south_east(spec, sh, ext)
    step_massif_walls(spec, sh)
    if LEDGE_EVERY:
        sh.pieces += ledge_hangs(sh)
    sh.pieces += [piece(k, x, y, z, yaw, "underside") for k, x, y, z, yaw in HERO]
    sh.pieces += [piece(k, x, y, z, 0, "underside") for k, x, y, z in MISTS]
    sh.pieces = break_rim_lips(sh.pieces)
    # (meadow5b) the rim root hangs go (the lips' moss curtains dress the rim now), paying for the bridgehead plinth (Rim + Underside may not rise)
    hangs = sorted((p for p in sh.pieces if p.get("role") == "bluff" and p["kit"].startswith("T_Rock_Hang")),
                   key=lambda p: (p["p"][0], p["p"][2]))
    drop = {id(p) for p in hangs}
    sh.pieces = [p for p in sh.pieces if id(p) not in drop]
    cx = cz = 2.5 * CELL
    out = []
    for p in sh.pieces:
        k = p["kit"]
        # only the turf changes colour by area: lips (and their corner lips) take the cell's palette; cliffs, corners,
        # step caps and hangs stay in the island rock palette (13 Dec review: per-cell rock showed full-height colour
        # seams at every area border from the hub)
        rim = p.get("role") == "bluff" and k.startswith(TURF)
        if p.get("role") == "massif" and k.startswith("T_Rock_Lip"):
            # a massif wall's lip lies on the higher neighbour (a stage, or another massif cell)
            pal = cell_palette(spec, p["p"][0], p["p"][2])
            if pal and pal != spec.params.get("massif_palette"):
                p["palette"] = pal
        if rim:
            # the cell this piece belongs to: step 12 studs from its pivot toward the island centre
            x, z = p["p"][0], p["p"][2]
            d = math.hypot(cx - x, cz - z) or 1.0
            pal = pal_of_cell(spec, x + (cx - x) / d * 12, z + (cz - z) / d * 12)
            if pal and pal != spec.params.get("massif_palette"):
                p["palette"] = pal
        if k.startswith(("T_Rock_Lip_", "T_Rock_Hang")) and abs(p["p"][2] - (BRIDGE[1] - 1)) < 4 \
                and BRIDGE[0] - 40 < p["p"][0] < BRIDGE[0] + 40:
            w = foot(k)[0]
            a0, a1 = p["p"][0] - w / 2, p["p"][0] + w / 2
            if a1 <= BRIDGE_GAP[0] or a0 >= BRIDGE_GAP[1]:
                out.append(p)
                continue
            if k.startswith("T_Rock_Hang"):
                continue
            v = k[-1]
            for lo, hi in ((a0, min(a1, BRIDGE_GAP[0])), (max(a0, BRIDGE_GAP[1]), a1)):
                a = lo
                while hi - a >= 8:
                    pw = next(w2 for w2 in (64, 32, 16, 8) if w2 <= hi - a)
                    q = dict(p, kit=f"T_Rock_Lip_{pw}_{v}", p=[a + pw / 2, p["p"][1], p["p"][2]])
                    meta(q["kit"])
                    out.append(q)
                    a += pw
            continue
        out.append(p)
    sh.pieces = out


# hand-placed hero fragments (island-local; role underside, island palette): grassy islets floating in front of the
# high south-east faces (Meadow_15/16, seen from the hub and the Puff Bridge, clear of the bridge and Meadow_16's
# clouds) and off the east rim (seen from the glide lane, south of it)
# (pass 3) none: the south-east three stood in the sight line from hub plots 3 and 4 to Sugar Shelf, and the Rim +
# Underside triangles may not rise (the stepped rim and the cove cost about 7k)
HERO: list = []
STEP_CAP = 30   # a rim step between neighbouring outer cells taller than this gets a corner stack on the upper cell


def step_caps(spec, ext) -> list[dict]:
    """The composer has no cap for a tall rim step (README "Known limits of the exterior": Meadow_16 over Meadow_01,
    75 studs): where two neighbouring rim cells differ by more than STEP_CAP, stack CornerOut courses on the upper
    cell's corner from its cliff top down to the lower floor, so the step turns a rounded rock corner instead of
    showing the straights' and lobes' flat end faces."""
    if (ext or {}).get("step_min") is not None:
        return []  # (v2) the core exterior caps rim steps itself (exterior.end_kind "step": CornerOut, LipOut, step lobe)
    from compose.shell import piece
    out = []
    for cell, e, f in exterior.perimeter(spec):
        dx, dz = EDGES[e]
        for side in (-1, 1):
            perp = (0, side) if dx else (side, 0)
            nb = (cell[0] + perp[0], cell[1] + perp[1])
            if spec.cell_kind(nb) == "outer" or not spec.is_outer_edge(nb, e):
                continue
            nf = spec.cell_floor(nb)
            if nf is None or f - nf <= STEP_CAP:
                continue
            ctr = (cell[0] * CELL + HALF, cell[1] * CELL + HALF)
            cp = (ctr[0] + dx * HALF + perp[0] * HALF, ctr[1] + dz * HALF + perp[1] * HALF)
            cyaw = yaw_two((0, -1), (-1, 0), (dx, dz), perp)
            px, pz = cp[0] - dx * 4 - perp[0] * 4, cp[1] - dz * 4 - perp[1] * 4
            top = f - 0.5
            v = "ABC"[(cell[0] + cell[1]) % 3]
            # down past the lower floor, the last course sinking into the lower cell's rim cliff (no gap under it)
            while top > nf - 0.5:
                fit = [h for h in ext["heights"] if top - h >= nf - 26]
                h = max(fit) if fit else min(ext["heights"])
                out.append(piece(ext["corner_out"].format(h=h, v=v), px, top - h, pz, cyaw, "bluff"))
                top -= h
            out.append(piece(ext["lip_out"].format(v=v), px, f - exterior.LIP_DROP, pz, cyaw, "bluff"))
    return out


# ---- pass 3 (14 Dec): the hub-facing walls ----------------------------------------------------------------------------
# Review item 8: from hub plots 2 to 4 Meadow's south-east read as one 150-stud sheet (Meadow_16/15's H48 rim over their
# lobes, and Meadow_01's 75-stud wall up to Meadow_16), and it hid Sugar Shelf from plots 3 and 4.
# - COVE: Meadow_15's south-east quadrant is open sky through the whole island (the recipe leaves it without ground);
#   its rim, corners and lobes are rebuilt here. From plots 3 and 4 Sugar Shelf shows past it.
# - STEPPED rim: the H48 rim courses of the hub-facing runs become two H24 courses, the lower one STEP studs out, with a
#   turf ledge (ground tiles and a lip) between them; ledge dressing goes in the stage files (LEDGE_DRESS).
# - SETBACK: Meadow_01's wall up to Meadow_16 keeps its H48 course on the cell edge, and its H32 course stands
#   SETBACK studs back inside Meadow_16 (whose west tile column the recipe drops), with a dressed turf ledge between.
STEP = 16
SETBACK = 16
COVE = (576.0, 576.0, 640.0, 640.0)         # island-local x0, z0, x1, z1 (Meadow_15's south-east quadrant)


def _np(v):
    import numpy as np
    return np.array(v, float)


def _piece(k, x, y, z, yaw, role, **kw):
    from compose.shell import piece
    return piece(k, x, y, z, yaw, role, **kw)


# ---- pass 5 (14 Dec): the hub-facing side as a slope, not a wall of shelves -------------------------------------------
# - SOUTH_DROP: the south tile row of Meadow_16 and Meadow_15 sits 4 or 8 under its stage floor (the recipes lower it),
#   and the rim under it drops with it: the rim line steps down and up along the face instead of one level;
# - every 32-stud block of a stepped run picks its own lower-course height (16, 24 or 32 of the 48), so the turf ledges
#   sit at three heights, staggered block to block (no continuous shelf); return faces close the steps between blocks;
# - ledges carry trees and bushes (stage files, LEDGE_TREES), a fall pours down Meadow_16's face to a mist cloud.
SOUTH_DROP = [(480, 576, -8)]   # island x ranges, row z 624..640 (one 8-stud band: no new terrace meshes)
LOWS = (16, 32, 24, 32, 16, 24, 32, 16)                                        # lower-course height per 32 block


def south_drop(x) -> float:
    for a0, a1, d in SOUTH_DROP:
        if a0 <= x < a1:
            return float(d)
    return 0.0


def low_of(a) -> int:
    """Lower-course height (of the 48) for the 32-stud block holding island coordinate a along a run."""
    return LOWS[int(a // 32) % len(LOWS)]


def stepped_segments(a0, a1, line, out, f, drop=None):
    """[(a0, a1, width, top, ledge)] of a stepped run: pieces of 32 aligned to the island's 32 grid (16 at the ends and
    where the floor drop changes), each with its rim top (floor + drop - 0.5) and ledge walk level."""
    cuts = {a0, a1}
    for k in range(int(a0 // 16) + 1, int(a1 // 16) + 1):
        c = 16 * k
        if a0 < c < a1 and (c % 32 == 0 or (drop and drop(c - 1) != drop(c))):
            cuts.add(c)
    xs = sorted(cuts)
    out_ = []
    for lo, hi in zip(xs, xs[1:]):
        w = hi - lo
        mid = (lo + hi) / 2
        d = drop(mid) if drop else 0.0
        top = f + d - 0.5
        low = low_of(lo if w == 32 else mid)
        out_.append((lo, hi, int(w), top, top - 48 + low + 0.5, low))
    return out_


def rim_run(ext, pick, place, a0, a1, line, along, out, f, stepped, variants=None, drop=None):
    """One straight rim run on the boundary `line` (x = line for an E/W face, z = line for an N/S face) from a0 to a1
    along `along`, facing `out`, for a cell floor f: rock cliff courses and lips as exterior.rim_layout lays them, or,
    stepped (pass 5): per 32-stud block an upper course on the boundary and a lower course STEP out, the split varying
    block to block (stepped_segments), turf and a lip on each ledge, return faces between unequal neighbours."""
    out, along = _np(out), _np(along)
    yaw = yaw_for((0, -1), tuple(int(v) for v in out))
    H = exterior.bluff_height(ext, f)
    top = f - 0.5
    vs = variants or ext["variants"]
    if not (stepped and H == 48):
        e2 = dict(ext, variants=vs)
        a = a0
        for w, v in exterior.partition(int(round(a1 - a0)), e2, pick):
            mid = a + w / 2
            bp = (_np([line, mid]) if out[0] else _np([mid, line]))
            p = bp - out * 2
            place(ext["cliff"].format(w=w, h=H, v=v), p[0], top - H, p[1], yaw)
            lp = bp - out * 1.0
            place(ext["lip"].format(w=w, v=v), lp[0], f - exterior.LIP_DROP, lp[1], yaw)
            a += w
        return []
    segs = stepped_segments(a0, a1, line, out, f, drop)
    for i, (lo, hi, w, tp, ledge, low) in enumerate(segs):
        v = vs[(int(lo // 16) * 7) % len(vs)]
        mid = (lo + hi) / 2
        bp = (_np([line, mid]) if out[0] else _np([mid, line]))
        p = bp - out * 2
        place(ext["cliff"].format(w=w, h=48 - low, v=v), p[0], ledge - 0.5, p[1], yaw)
        q = p + out * STEP
        place(ext["cliff"].format(w=w, h=low, v=v), q[0], tp - 48, q[1], yaw)
        for t in range(w // 16):
            c = bp + along * (lo - mid + 8 + 16 * t) + out * (STEP / 2)
            place(("T_Ground_Flat_C", "T_Ground_Flat_D")[int(abs(c[0] * 3 + c[1])) % 2], c[0], ledge - 4, c[1],
                  90 * (int(abs(c[0] + c[1] * 7)) % 4))
        lp = bp + out * (STEP - 1)
        place(ext["lip"].format(w=w, v=v), lp[0], ledge - exterior.LIP_DROP, lp[1], yaw)
        lp = bp - out * 1.0
        place(ext["lip"].format(w=w, v=v), lp[0], tp + 0.5 - exterior.LIP_DROP, lp[1], yaw)
        if i == 0:
            continue
        # return faces at the join with the previous block: the taller one's open end faces the shorter one
        plo, phi, pw, ptp, pledge, plow = segs[i - 1]

        def ret(y_lo, y_hi, sgn, c_out, v=v):
            """Rock across the join, face toward along*sgn, covering heights y_lo..y_hi, centred c_out out."""
            d = y_hi - y_lo
            if d < 0.5:
                return
            fdir = along * sgn
            ryaw = yaw_for((0, -1), tuple(int(x) for x in fdir))
            jp = (_np([line, lo]) if out[0] else _np([lo, line])) + out * c_out - fdir * 2
            y = y_hi
            while y > y_lo + 0.5:
                h = 16 if y - y_lo > 8 else 8
                place(ext["cliff"].format(w=32, h=h, v=v), jp[0], y - h, jp[1], ryaw)
                y -= h
        # the upper course and its turf: tops differ where the floor drop changes
        if abs(ptp - tp) > 0.5:
            hi_first = ptp > tp
            ret(min(ptp, tp), max(ptp, tp), 1 if hi_first else -1, 4)
        # the ledges
        if abs(pledge - ledge) > 0.5:
            hi_first = pledge > ledge
            ret(min(pledge, ledge) - 0.5, max(pledge, ledge) - 0.5, 1 if hi_first else -1, STEP / 2 + 4)
    return segs


def corner_out(ext, place, corner, out, perp, f, v):
    """Convex corner (as exterior.rim_layout): CornerOut and LipOut; perp points from the run toward the corner."""
    out, perp = _np(out), _np(perp)
    H = exterior.bluff_height(ext, f)
    cyaw = yaw_two((0, -1), (-1, 0), tuple(int(x) for x in out), tuple(int(x) for x in perp))
    p = _np(corner) - out * 4 - perp * 4
    place(ext["corner_out"].format(h=H, v=v), p[0], f - 0.5 - H, p[1], cyaw)
    place(ext["lip_out"].format(v=v), p[0], f - exterior.LIP_DROP, p[1], cyaw)


def corner_in(ext, place, corner, out, o2, f, v):
    """Concave corner (as exterior.rim_layout): CornerIn and LipIn; o2 is the other face's outward normal."""
    out, o2 = _np(out), _np(o2)
    H = exterior.bluff_height(ext, f)
    cyaw = yaw_two((0, -1), (-1, 0), tuple(int(x) for x in out), tuple(int(x) for x in o2))
    p = _np(corner) + out * 2 + o2 * 2
    place(ext["corner_in"].format(h=H, v=v), p[0], f - 0.5 - H, p[1], cyaw)
    place(ext["lip_in"].format(v=v), p[0], f - exterior.LIP_DROP, p[1], cyaw)


def south_east(spec, sh, ext):
    """Rebuild the hub-facing south-east rim: Meadow_16's and Meadow_15's south rims stepped, Meadow_15's east rim
    stepped down to the cove, the cove's faces, corners and lobes, and Meadow_16's south-west corner stepped down to
    the SETBACK ledge over Meadow_01."""
    import numpy as np
    rng = np.random.default_rng(1415)
    pick = exterior.NoRepeat(rng)
    x0, z0, x1, z1 = COVE
    f16, f15 = spec.floor("Meadow_16"), spec.floor("Meadow_15")

    def gone(p):
        x, z = p["p"][0], p["p"][2]
        if p.get("role") == "bluff":
            # the old south rim of Meadow_16 and Meadow_15 and the east rim of Meadow_15 (its corners included)
            return (abs(z - 638) < 7 and x >= 385) or (abs(x - 638) < 7 and z > 512)
        if p.get("role") == "underside":
            # under the cove: the corner lobe, extras and dressing
            return x0 - 6 < x < x1 + 12 and z0 - 6 < z < z1 + 12
        return False
    sh.pieces = [p for p in sh.pieces if not gone(p)]
    add = []

    def place(role):
        return lambda k, x, y, z, yaw: add.append(_piece(k, x, y, z, yaw, role))
    rim, under = place("bluff"), place("underside")
    # Meadow_16's south-west corner: the step down to Meadow_01 now lands on the SETBACK ledge (Meadow_01 floor + 42):
    # the old corner stack drops to the ledge, a new corner caps the upper courses SETBACK further east
    ledge_top = spec.floor("Meadow_01") + 42.0
    vC = "A"
    # (pass 6) 4 east of the old 388: at 388 its 24-stud box reached x 376 and cut the bridge's east railing (x 356..380)
    rim("T_Rock_CornerOut_H48_" + vC, 392, ledge_top - 48, 636, 90)
    rim(ext["lip_out"].format(v=vC), 392, ledge_top + 0.5 - exterior.LIP_DROP, 636, 90)
    rim("T_Rock_CornerOut_H32_" + vC, 384 + SETBACK + 4, f16 + south_drop(404) - 0.5 - 32, 636, 90)
    rim(ext["lip_out"].format(v=vC), 384 + SETBACK + 4, f16 + south_drop(404) - exterior.LIP_DROP, 636, 90)
    rim(ext["cliff"].format(w=16, h=16, v=vC), 384 + SETBACK + 8, ledge_top + 0.5 - 16, 638, 180)
    # (meadow5b, 14 Dec: Studio showed a dark slot here, right of the Puff Bridge landing) under that corner the face
    # stopped at ledge_top - 48 and the lobe swept in behind Meadow_01's deeper rim: a plinth of courses carries the
    # face down to Meadow_01's cliff foot and a corner turns it, so the bridgehead sits in solid rock
    foot01 = spec.floor("Meadow_01") - 0.5 - exterior.bluff_height(ext, spec.floor("Meadow_01"))
    y = ledge_top - 48
    h = 16    # one course down to 2.5 above Meadow_01's cliff foot, where its lobe's bulge takes over
    # straights only: Meadow_01's rim on the same plane closes the west side (x 384), no corner needed
    rim(ext["cliff"].format(w=16, h=h, v=vC), 392, y - h, 638, 180)
    rim(ext["cliff"].format(w=32, h=h, v=vC), 416, y - h, 638, 180)
    # south rims, stepped
    rim_run(ext, pick, rim, 384 + SETBACK + 16, 512, 640, (1, 0), (0, 1), f16, True, drop=south_drop)
    rim_run(ext, pick, rim, 512, x0 - 16, 640, (1, 0), (0, 1), f15, True, drop=south_drop)
    # Meadow_15's east rim down to the cove, stepped
    rim_run(ext, pick, rim, 512, z0 - 16, 640, (0, 1), (1, 0), f15, True)
    # the cove: its west face (facing east, Cloudberry Spring falls down it, so plain) and its north face (facing the
    # hub, stepped), the two outer corners and the inner corner
    # (pass 5: variant B pinned, as before the stepped runs changed the picker's sequence: its face meets the far mesh)
    rim_run(ext, pick, rim, z0 + 16, z1 - 16, x0, (0, 1), (1, 0), f15, False, variants=["B"])
    rim_run(ext, pick, rim, x0 + 16, x1 - 16, z0, (1, 0), (0, 1), f15, True)
    corner_out(ext, rim, (x0, z1), (0, 1), (1, 0), f15 + south_drop(x0 - 8), "B")  # south rim meets the cove's west face
    corner_out(ext, rim, (x1, z0), (1, 0), (0, 1), f15, "C")     # east rim meets the cove's north face
    corner_in(ext, rim, (x0, z0), (1, 0), (0, 1), f15, "A")
    # lobes under the cove's faces (as under_layout: 64 wide, 28 in from the face, hanging from the cliff bottom)
    bottom = f15 - 0.5 - 48
    H, top = exterior.lobe_fit(ext, bottom, f15, sh.core_top)
    under(ext["under_rim"].format(h=H, v="B"), x0 - 28, top - H, (z0 + z1) / 2, yaw_for((0, -1), (1, 0)))
    # (pass 6) the cove's north face (toward the hub) read as one flat brown lobe slab from the NE hub spawns: an H24
    # course carries the face on down, the lobe hangs from under it, buttresses of different jut break the line
    rim(ext["cliff"].format(w=64, h=24, v="C"), (x0 + x1) / 2, top - 24, z0 - 2, 180)
    under(ext["under_rim"].format(h=H, v="C"), (x0 + x1) / 2, top - 24 - H, z0 - 28, yaw_for((0, -1), (0, 1)))
    # (meadow5c) under Meadow_16's stepped south rim the deep body showed navy through a cave at bridge level: lobes
    # hang from the rim's lower course, 28 in from the face (as under_layout), so the face reads as lit rock down to
    # well under the bridge deck
    # under the stepped run's lower course (STEP out from the face): an H16 course carries that face on down toward
    # bridge level, then lobes hang from it, so no overhang or cave is left at the landing
    for lx, fl in ((416, f16), (480, f16), (544, f15)):
        tp = fl + south_drop(lx) - 0.5 - 48
        v = ("A", "C")[lx // 64 % 2]
        rim(ext["cliff"].format(w=64, h=16, v=v), lx, tp - 16, 640 + STEP - 2, 180)
        under(ext["under_rim"].format(h=72, v=v), lx, tp - 16 - 72, 640 + STEP - 28, yaw_for((0, -1), (0, 1)))
    # (pass 6, review item 8) the Puff Bridge's end piece (island x 356..380, z 640..656, deck -10) hung its posts in
    # the air past the face: a buttress rib under it, top just under the deck, so the bridgehead sits on rock
    add.append(_piece("T_Rock_Buttress_32_H32_A", 368, -10.5 - exterior.grid_h("T_Rock_Buttress_32_H32_A"), 638, 180,
                      "bluff", outcrop=True))
    # (pass 6, review item 2) the east flank under Meadow_13..15's rim read as one flat slab of the body from the NE hub
    # spawns: outcrops of different jut hang from the rim's foot (EAST_OUTCROPS)
    for k, x, z, yaw, top in EAST_OUTCROPS:
        lobe = k.startswith("T_Rock_UnderRim")
        add.append(_piece(k, x, top - exterior.grid_h(k), z, yaw, "underside" if lobe else "bluff", outcrop=True))
    sh.pieces += add
    return len(add)


# (kit, island x, z, yaw, top y): outcrops of different jut (4, 12) hanging from the rim foot on the cove's north face
# (z 576, facing the hub), whose lobe read as one flat brown slab from the NE hub spawns (south_east). Lobes are painted
# as dark under-rock, so outcrops are buttresses (cliff paint)
EAST_OUTCROPS = [("T_Rock_Buttress_32_H32_A", 592, 576 - 2 + 4, 180, 21.5),
                 ("T_Rock_Buttress_32_H48_A", 624, 576 - 2 + 12, 180, 21.5)]


RIM_KITS = ("T_Rock_Cliff_", "T_Rock_Corner", "T_Rock_Lip", "T_Rock_Hang", "T_Rock_Headland", "T_Rock_Buttress",
            "T_Rock_Bastion")


def rim_owned(p: dict) -> bool:
    """A shell piece the rim footprint owns: the rim (role bluff: cliffs, corners, lips, hangs, headlands,
    buttresses, bastions) and the lobes under it. (The committed shell carries no ledge roots: they stay out.)"""
    k = p["kit"]
    if p.get("role") == "bluff":
        return k.startswith(RIM_KITS)
    return p.get("role") == "underside" and k.startswith("T_Rock_UnderRim")


def in_south_east(p: dict) -> bool:
    """A silhouette feature (headland, buttress, bastion) on the hub-facing south-east rim, which south_east()
    rebuilds stepped (Meadow pass 3): the south rim from x 384, the east rim from z 512 and the cove. That rim keeps
    its own design; south_east() already laid its cliffs."""
    if p.get("outcrop") or not p["kit"].startswith(("T_Rock_Headland", "T_Rock_Buttress", "T_Rock_Bastion")):
        return False
    x, z = p["p"][0], p["p"][2]
    return (z > 600 and x >= 384) or (x > 600 and z >= 512)


MASSIF_TREES = 4


def rim_only(mod, spec) -> dict:
    """(silhouette3) Rebuild only the outer rim footprint in the committed _island.json: the shell is composed in
    memory as main() would (finish_shell included), then its rim, lobes and ledge roots replace the committed ones;
    the core, extras, hero fragments and massif stay exactly as committed, and no stage file is touched."""
    from compose import shell as shell_mod
    path = os.path.join(spec.dir, "_island.json")
    cur = json.load(open(path))
    got = {}
    orig = shell_mod.Shell.write

    def grab(self, extra=None):
        finish_shell(spec, self)
        got["pieces"] = self.pieces
        return path
    shell_mod.Shell.write = grab
    try:
        build_shell(mod, spec, getattr(mod, "ISLAND_EXTRA", None))
    finally:
        shell_mod.Shell.write = orig
    def mist(p):  # the shell's mist clouds (MISTS) come from the composed shell, like the rim
        return p.get("role") == "underside" and p["kit"].startswith("K_Cloud")
    def landing_frag(p):  # (meadow5c, pass 6) the floating fragments pay for the plinth, bridgehead and east outcrops
        return p["kit"].startswith("T_Rock_Fragment_") and p.get("role") == "underside"
    keep = [p for p in cur["pieces"] if not rim_owned(p) and not mist(p) and not landing_frag(p)]
    # (pass 6) the massif woods to MASSIF_TREES per cell (meadow.py massif() does the same on a full run)
    seen = {}
    trimmed = []
    for p in keep:
        if p.get("role") == "massif" and p["kit"].startswith("N_Tree"):
            c = (int(p["p"][0] // CELL), int(p["p"][2] // CELL))
            seen[c] = seen.get(c, 0) + 1
            if seen[c] > MASSIF_TREES:
                continue
        trimmed.append(p)
    keep = trimmed
    new = [p for p in got["pieces"] if (rim_owned(p) and not in_south_east(p)) or mist(p)]
    cur["pieces"] = keep + new
    # the kept fragments clear the new rim art by 40 (review pass 3 item 15)
    moved = exterior.push_fragments(cur["pieces"], exterior.BASE["fragment_clear"], 5 * CELL)
    with open(path, "w") as fh:
        json.dump(cur, fh, indent=1)
        fh.write("\n")
    return {"kept": len(keep), "rim": len(new), "fragments moved": moved}


def main():
    if "--rim-only" in sys.argv:
        mod, spec = load_island("Meadow")
        print("rim-only:", rim_only(mod, spec))
        zfight.fix_island(spec.island)
        if "--no-validate" not in sys.argv:
            validate([spec.layout_path(sid) for sid in spec.stage_ids])
        return
    mod, spec = load_island("Meadow")
    assert exterior.ext_of(merged_theme(spec)), "islands/meadow.py PARAMS theme has no exterior"
    paths = []
    for sid in spec.stage_ids:
        r = splice_stage(mod, spec, sid)
        if r["unique"] > LIMITS["uniqueMeshes"]:
            # over the unique-mesh budget: walls of 32 only (fillers 16 and 8), one width fewer per course height
            r = splice_stage(mod, spec, sid, widths={32: 1.0})
            r["walls"] = "32 only"
        paths.append(spec.layout_path(sid))
        print(f"{sid}: {r}")
    # the shell, with the exterior; the finishing pass runs before it is written
    from compose import shell as shell_mod
    orig = shell_mod.Shell.write

    def write(self, extra=None):
        finish_shell(spec, self)
        return orig(self, extra)
    shell_mod.Shell.write = write
    try:
        build_shell(mod, spec, getattr(mod, "ISLAND_EXTRA", None))
    finally:
        shell_mod.Shell.write = orig
    # (pass 7, holes7) seals on the open piece sides, before z-fighting is settled
    from compose import seal
    seal.seal(spec.island, fast=True)
    zfight.fix_island(spec.island)
    seal.settle(spec.island)   # a seal zfight could not separate gives way
    from compose import sealmerge
    sealmerge.merge(spec.island)   # one mesh per cell and palette (phone cost)
    from voxkit import kit as _kit
    _kit.manifest()
    if "--no-validate" not in sys.argv:
        validate(paths)


if __name__ == "__main__":
    main()
