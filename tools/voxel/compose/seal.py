"""Seal open ground-tile sides (pass 7, holes7).

Ground tiles (every family: T_Ground_Flat, C_Ground_*, X_Ground_*, St_Ground_*, St_CloudFloor_*, H_PlazaTile ...)
have all four sides closed: next to another tile, or against the rock or terrace that carries the step down, nobody
sees them. Where a tile's side is open to the air (a step down whose terrace edge stops short, a stair landing, a
ledge tile over a drop, a tile beside a waterfall slot) Roblox culls the tile's back faces and the side reads as a
hole straight through the ground (holecheck.py "backface"). This pass stands a T_Ground_Skirt_16 against every
exposed 16-stud stretch of a tile side, in the tile's own layout file and palette.

Which sides: holecheck.py renders the island from its viewpoints; for every hole pixel whose nearest surface is a
tile's back face it records the side the view ray went in through (entry_sides). Stretches of closed tile sides with
MIN_PIX or more such pixels get a skirt, so only sides a player can actually see through are sealed (a side open to
a sealed cavity under a wall costs nothing).

Idempotent: skirts from an earlier run (note SKIRT_NOTE) are taken out first. Run after the layouts are written and
before zfight.fix_island (cli.py and meadow_ext.py do).

  python3 tools/voxel/compose/seal.py Meadow [Candy ...] [--dry]
"""
from __future__ import annotations

import math
import os
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import numpy as np  # noqa: E402

from voxkit import kit  # noqa: E402
import zfight  # noqa: E402

SKIRT = "T_Ground_Skirt_16"
SKIRT_NOTE = "skirt (holes7)"
MIN_PIX = 30      # hole pixels through one stretch (all views) before it gets a skirt
SIDES = {"+x": (1, 0), "-x": (-1, 0), "+z": (0, 1), "-z": (0, -1)}


def is_tile(meta: dict | None) -> bool:
    """A walkable tile whose open sides would show: category tile, walkable, 2 to 4.5 studs thick."""
    if not meta or meta.get("category") != "tile" or "walkable" not in meta.get("tags", []):
        return False
    h = (meta.get("meshSizeStuds") or [0, 0, 0])[1]
    return 1.5 <= h <= 4.5 and any(s in SIDES for s in meta.get("closedSides", []))


def find(island: str, index=None, fast=False, log=print):
    """[(placed tile, side, skirt island position, yaw, pixels)] for tile-side stretches that holecheck.py saw a
    hole through (the hole ray went into the tile through that closed side), and the raws/scene to edit."""
    import holecheck
    index = index or kit.all_entries(include_examples=True)
    a = holecheck.parser().parse_args([island] + (["--fast"] if fast else []))
    holes, items, sc, sides, table = holecheck.run_island(island, a, log=lambda *x: None)
    raws: dict = {}
    scene = zfight.hub_scene(raws) if island == "Hub" else zfight.island_scene(island, raws)
    by_pos: dict = {}
    for pc in scene:
        by_pos.setdefault((pc.kid, tuple(np.round(pc.p, 1))), pc)
    out = []
    for (q, side, k), n in sorted(sides.items()):
        if n < MIN_PIX or side not in SIDES:
            continue
        stage, kid, p = table[q]
        meta = index.get(kid)
        if not is_tile(meta) or side not in meta.get("closedSides", []):
            continue
        pc = by_pos.get((kid, tuple(np.round(p, 1))))
        if pc is None or pc.raw is None:
            continue
        R, P, lo, hi = holecheck.BOXES[q]
        lx, lz = SIDES[side]
        ax = 0 if lx else 2
        al = 2 if lx else 0
        n_str = max(1, int(round((hi[al] - lo[al]) / 16.0)))
        k = min(max(k, 0), n_str - 1)
        local = np.zeros(3)
        local[ax] = hi[ax] if (lx > 0 or lz > 0) else lo[ax]
        local[al] = lo[al] + 8 + 16 * k
        o = R @ np.array([lx, 0, lz], float)
        top = P[1] + hi[1]
        w = R @ local + P
        sp = np.array([w[0] + o[0] * 0.5, top - 4.0, w[2] + o[2] * 0.5])
        yaw = int(round(math.degrees(math.atan2(-o[0], -o[2])))) % 360
        out.append((pc, side, sp, yaw, n))
    return out, raws, scene


def _container(raws, pc):
    """The list holding pc.raw and the origin its coordinates are relative to."""
    data = raws[pc.file]
    for key in ("pieces",):
        lst = data.get(key) or []
        if any(x is pc.raw for x in lst):
            return lst
    sh = data.get("shell")
    if isinstance(sh, dict) and any(x is pc.raw for x in sh.get("pieces") or []):
        return sh["pieces"]
    for ch in data.get("chunks") or []:
        if any(x is pc.raw for x in ch.get("pieces") or []):
            return ch["pieces"]
    return None


def seal(island: str, dry=False, fast=False, log=print) -> int:
    """Take out old skirts, add one per exposed tile-side stretch, write the files. Returns the number added."""
    index = kit.all_entries(include_examples=True)
    if SKIRT not in index:
        log(f"seal: {SKIRT} is not built; run build.py {SKIRT}")
        return 0
    raws: dict = {}
    scene = zfight.hub_scene(raws) if island == "Hub" else zfight.island_scene(island, raws)
    removed = 0
    for f, data in raws.items():
        lists = [data.get("pieces") or []]
        sh = data.get("shell")
        if isinstance(sh, dict):
            lists.append(sh.get("pieces") or [])
        lists += [ch.get("pieces") or [] for ch in data.get("chunks") or []]
        for lst in lists:
            n = len(lst)
            lst[:] = [x for x in lst if x.get("note") != SKIRT_NOTE]
            removed += n - len(lst)
    if removed and not dry:
        zfight.write_raws(raws)
    found, raws, scene = find(island, index, fast=fast, log=log)
    added = 0
    seen = set()
    for pc, s, sp, yaw, n in found:
        key = (id(pc.raw), tuple(np.round(sp, 2)))
        if key in seen:
            continue
        seen.add(key)
        lst = _container(raws, pc)
        if lst is None:
            continue
        local = np.asarray(pc.raw["p"], float) + (sp - pc.p)
        sk = {"kit": SKIRT, "p": [round(float(v), 3) for v in local], "yaw": yaw, "solid": False, "class": "detail",
              "note": SKIRT_NOTE}
        for k in ("palette", "role"):
            if pc.raw.get(k):
                sk[k] = pc.raw[k]
        lst.append(sk)
        added += 1
    files = [] if dry else zfight.write_raws(raws)
    log(f"seal {island}: {removed} old skirts out, {added} exposed tile-side stretches skirted, {len(files)} files")
    return added


def main():
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("islands", nargs="+")
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--fast", action="store_true", help="holecheck's fast viewpoints")
    a = ap.parse_args()
    for isl in a.islands:
        seal(isl, dry=a.dry, fast=a.fast)


if __name__ == "__main__":
    main()
