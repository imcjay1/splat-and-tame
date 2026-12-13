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
RECOMPOSE = {"Meadow_15", "Meadow_16"}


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
    # a wall's turf lip lies on the upper side (its pivot is 1 stud into the higher cell): it takes that cell's
    # palette, or the lip of a lower stage in another area paints the wrong grass on the upper stage's edge
    # The rock of every wall is in the island rock palette, so walls and the shell's rim read as one rock mass and
    # only the turf changes colour between areas.
    o = spec.stage_origin(sid)
    rock_pal = spec.params.get("massif_palette")
    for p in rock:
        p.pop("palette", None)
        if p["kit"].startswith(TURF):
            pal = cell_palette(spec, o[0] + p["p"][0], o[2] + p["p"][2])
            if pal and pal != cur["palette"]:
                p["palette"] = pal
        elif rock_pal and rock_pal != cur["palette"]:
            p["palette"] = rock_pal
    out += rock
    slabs = [s for s in cur.get("collisionSlabs", []) if not str(s.get("note", "")).startswith("wall ")]
    slabs += [s for s in gen["collisionSlabs"] if str(s.get("note", "")).startswith("wall ")]
    cur["pieces"], cur["collisionSlabs"] = out, slabs
    post_stage(spec, sid, cur)
    out = cur["pieces"]
    with open(path, "w") as fh:
        json.dump(cur, fh, indent=1)
        fh.write("\n")
    return {"rim": n_rim, "oldWall": n_wall, "parapets": n_par, "rock": len(rock), "moved": n_moved,
            "unique": piece_stats(out)["unique"]}


# ledge dressing in the stage files (stage-local, on the stepped rim's turf ledge or the SETBACK ledge): (kit, x, z,
# yaw); y comes from the ledge. Low bushes and small trees only: nothing may rise into the sight line to Sugar Shelf.
LEDGE_DRESS = {
    # Meadow_01: the SETBACK ledge over Burrow Green (x 64 to 80, 42 up)
    "Meadow_01": [("N_Bush_L_A", 73, -46, 0), ("N_Tree_Puff_S_A", 72, -20, 90), ("N_Bush_M_B", 71, 2, 180),
                  ("N_Tree_Puff_S_A", 72, 28, 0), ("N_Bush_M_A", 71, 50, 270)],
    # Meadow_16 and Meadow_15: the stepped south rim's ledge (z 64 to 80, 24 under the floor)
    "Meadow_16": [("N_Bush_M_A", -10, 72, 0), ("N_Tree_Puff_S_A", 14, 72, 90), ("N_Bush_M_B", 40, 73, 180)],
    "Meadow_15": [("N_Bush_M_B", -52, 72, 90), ("N_Bush_M_A", -24, 73, 0),
                  # the cove's north face ledge (z 0 to 16, x 16 to 48) and Meadow_15's east rim ledge
                  ("N_Bush_M_A", 26, 8, 270), ("N_Bush_M_A", 72, -40, 90)],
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
    top = f - 0.5
    return (top - 24 + 0.5) - f


def post_stage(spec, sid, cur) -> None:
    if sid == "Meadow_01":
        setback_01(spec, cur)
    for k, x, z, yaw in LEDGE_DRESS.get(sid, []):
        cur["pieces"].append({"kit": k, "p": [float(x), ledge_y(spec, sid, x, z), float(z)], "yaw": yaw, "solid": False,
                              "class": "detail", "note": "ledge dressing (pass 3)"})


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


def finish_shell(spec, sh):
    """Step caps, ledge roots and hero fragments; per-cell palettes on the turf lips only (all rock, the lobes, core
    and extras stay in the island palette, Meadow_A, so the rock reads as one island); the Puff Bridge opening in the
    lip."""
    from compose.shell import piece
    ext = exterior.ext_of(merged_theme(spec))
    sh.pieces += step_caps(spec, ext)
    south_east(spec, sh, ext)
    if LEDGE_EVERY:
        sh.pieces += ledge_hangs(sh)
    sh.pieces += [piece(k, x, y, z, yaw, "underside") for k, x, y, z, yaw in HERO]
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


def rim_run(ext, pick, place, a0, a1, line, along, out, f, stepped, variants=None):
    """One straight rim run on the boundary `line` (x = line for an E/W face, z = line for an N/S face) from a0 to a1
    along `along`, facing `out`, for a cell floor f: rock cliff courses and lips as exterior.rim_layout lays them, or,
    stepped, two H24 courses with the lower one STEP out and a turf ledge between."""
    out, along = _np(out), _np(along)
    yaw = yaw_for((0, -1), tuple(int(v) for v in out))
    H = exterior.bluff_height(ext, f)
    top = f - 0.5
    e2 = dict(ext, variants=variants or ext["variants"])
    a = a0
    for w, v in exterior.partition(int(round(a1 - a0)), e2, pick):
        mid = a + w / 2
        bp = (_np([line, mid]) if out[0] else _np([mid, line]))
        p = bp - out * 2
        if stepped and H == 48:
            place(ext["cliff"].format(w=w, h=24, v=v), p[0], top - 24, p[1], yaw)
            q = p + out * STEP
            place(ext["cliff"].format(w=w, h=24, v=v), q[0], top - 48, q[1], yaw)
            ledge = top - 24 + 0.5            # the ledge's walk level: the lower course top is 0.5 under it
            for t in range(int(w // 16)):
                c = bp + along * (a - mid + 8 + 16 * t) + out * (STEP / 2)
                place(("T_Ground_Flat_C", "T_Ground_Flat_D")[int(abs(c[0] * 3 + c[1])) % 2], c[0], ledge - 4, c[1],
                      90 * (int(abs(c[0] + c[1] * 7)) % 4))
            lp = bp + out * (STEP - 1)
            place(ext["lip"].format(w=w, v=v), lp[0], ledge - exterior.LIP_DROP, lp[1], yaw)
        else:
            place(ext["cliff"].format(w=w, h=H, v=v), p[0], top - H, p[1], yaw)
        lp = bp - out * 1.0
        place(ext["lip"].format(w=w, v=v), lp[0], f - exterior.LIP_DROP, lp[1], yaw)
        a += w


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
    rim("T_Rock_CornerOut_H48_" + vC, 388, ledge_top - 48, 636, 90)
    rim(ext["lip_out"].format(v=vC), 388, ledge_top + 0.5 - exterior.LIP_DROP, 636, 90)
    rim("T_Rock_CornerOut_H32_" + vC, 384 + SETBACK + 4, f16 - 0.5 - 32, 636, 90)
    rim(ext["lip_out"].format(v=vC), 384 + SETBACK + 4, f16 - exterior.LIP_DROP, 636, 90)
    rim(ext["cliff"].format(w=16, h=16, v=vC), 384 + SETBACK + 8, ledge_top + 0.5 - 16, 638, 180)
    # south rims, stepped
    rim_run(ext, pick, rim, 384 + SETBACK + 16, 512, 640, (1, 0), (0, 1), f16, True)
    rim_run(ext, pick, rim, 512, x0 - 16, 640, (1, 0), (0, 1), f15, True)
    # Meadow_15's east rim down to the cove, stepped
    rim_run(ext, pick, rim, 512, z0 - 16, 640, (0, 1), (1, 0), f15, True)
    # the cove: its west face (facing east, Cloudberry Spring falls down it, so plain) and its north face (facing the
    # hub, stepped), the two outer corners and the inner corner
    rim_run(ext, pick, rim, z0 + 16, z1 - 16, x0, (0, 1), (1, 0), f15, False)
    rim_run(ext, pick, rim, x0 + 16, x1 - 16, z0, (1, 0), (0, 1), f15, True)
    corner_out(ext, rim, (x0, z1), (0, 1), (1, 0), f15, "B")     # south rim meets the cove's west face
    corner_out(ext, rim, (x1, z0), (1, 0), (0, 1), f15, "C")     # east rim meets the cove's north face
    corner_in(ext, rim, (x0, z0), (1, 0), (0, 1), f15, "A")
    # lobes under the cove's faces (as under_layout: 64 wide, 28 in from the face, hanging from the cliff bottom)
    bottom = f15 - 0.5 - 48
    H, top = exterior.lobe_fit(ext, bottom, f15, sh.core_top)
    under(ext["under_rim"].format(h=H, v="B"), x0 - 28, top - H, (z0 + z1) / 2, yaw_for((0, -1), (1, 0)))
    under(ext["under_rim"].format(h=H, v="C"), (x0 + x1) / 2, top - H, z0 - 28, yaw_for((0, -1), (0, 1)))
    sh.pieces += add
    return len(add)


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
    if not p["kit"].startswith(("T_Rock_Headland", "T_Rock_Buttress", "T_Rock_Bastion")):
        return False
    x, z = p["p"][0], p["p"][2]
    return (z > 600 and x >= 384) or (x > 600 and z >= 512)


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
    keep = [p for p in cur["pieces"] if not rim_owned(p)]
    new = [p for p in got["pieces"] if rim_owned(p) and not in_south_east(p)]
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
    zfight.fix_island(spec.island)
    if "--no-validate" not in sys.argv:
        validate(paths)


if __name__ == "__main__":
    main()
