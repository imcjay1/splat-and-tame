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
from compose.core import yaw_two  # noqa: E402
from compose.spec import CELL, EDGES, HALF  # noqa: E402
import zfight  # noqa: E402

OLD_WALL = ("T_Cliff_", "T_Terrace")      # wall courses and caps from the pre-exterior composer
TURF = ("T_Rock_Lip",)                    # lips, LipOut and LipIn: the only exterior pieces in per-area palettes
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
                  ("T_Waterfall_8x32_B", (66, -96, 40), (73, -96, 40), "with it")],
}


def move_props(sid, pieces) -> int:
    n = 0
    for k, a, b, _why in MOVES.get(sid, []):
        for p in pieces:
            if p["kit"] == k and any(max(abs(u - v) for u, v in zip(p["p"], q)) < 0.2 for q in (a, b)):
                p["p"] = [float(v) for v in b]
                n += 1
    return n


def splice_stage(mod, spec, sid: str, widths=None) -> dict:
    path = spec.layout_path(sid)
    cur = json.load(open(path))
    gen = compose_walls(mod, spec, sid, widths)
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
    with open(path, "w") as fh:
        json.dump(cur, fh, indent=1)
        fh.write("\n")
    return {"rim": n_rim, "oldWall": n_wall, "parapets": n_par, "rock": len(rock), "moved": n_moved,
            "unique": piece_stats(out)["unique"]}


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


LEDGE_EVERY = 2  # roots hang from the ledge at the foot of every 2nd tall rim cliff (H48, 32 wide or more)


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
HERO = [
    ("T_Rock_Fragment_L_B", 532, 24, 706, 90),
    ("T_Rock_Fragment_M_A", 606, -14, 690, 0),
    ("T_Rock_Fragment_S_B", 470, 34, 684, 180),
    ("T_Rock_Fragment_M_B", 702, 8, 436, 270),
    ("T_Rock_Fragment_S_A", 690, 30, 520, 0),
    ("T_Rock_Fragment_L_B", 712, -40, 560, 180),
]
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


def main():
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
