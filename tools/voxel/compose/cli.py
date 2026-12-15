#!/usr/bin/env python3
"""Island composer command line.

  python3 tools/voxel/compose/cli.py Meadow                       # every stage + _island.json, then validate
  python3 tools/voxel/compose/cli.py Meadow --stages Meadow_04 Meadow_05
  python3 tools/voxel/compose/cli.py Meadow --shell               # _island.json only
  python3 tools/voxel/compose/cli.py Meadow --review out.png      # review sheet (island views + every stage)
  python3 tools/voxel/compose/cli.py Meadow --views /tmp/rv       # per-stage review PNGs (top, entry, three-quarter)
  python3 tools/voxel/compose/cli.py Hub                          # the hub (islands/hub.py build())

After writing, a whole-island run seals the open piece sides a player could see through (compose/seal.py: ground
tiles, terrace ends, massif quarters, cliff backs; the seals live in _island.json), then every run settles z-fighting
island-wide (zfight.py fix_island: coplanar overlapping faces between
pieces get a small `nudge`, duplicates are dropped), so the files on disk always pass validate_layout zfight.

An island module lives in tools/voxel/compose/islands/<island>.py and exports PARAMS (IslandSpec params), one
recipe per stage named after the StageId in lower case (meadow_07(spec) -> Stage), and massif(stage) for massif cells.
"""
from __future__ import annotations

import argparse
import importlib
import json
import os
import subprocess
import sys

if __name__ == "__main__" and os.environ.get("PYTHONHASHSEED") != "0":
    os.environ["PYTHONHASHSEED"] = "0"
    os.execv(sys.executable, [sys.executable] + sys.argv)

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from compose.core import LIMITS  # noqa: E402
from compose.spec import IslandSpec  # noqa: E402
from compose.shell import Shell  # noqa: E402
from compose.theme import merged  # noqa: E402
import zfight  # noqa: E402


def load_island(name: str):
    mod = importlib.import_module(f"compose.islands.{name.lower()}")
    spec = IslandSpec(name, mod.PARAMS)
    return mod, spec


def build_stages(mod, spec, ids):
    paths = []
    for sid in ids:
        s = getattr(mod, sid.lower())(spec)
        out = s.write()
        paths.append(out)
        st = s.stats()
        flags = [k for k in ("tris", "meshParts", "neon", "transparent") if st[k] > LIMITS[k]]
        print(f"{sid}: {st['tris']} tris, {st['meshParts']} parts, {st['unique']} meshes, {st['slabs']} slabs + "
              f"{st['kitBoxes']} kit boxes, neon {st['neon']}, transparent {st['transparent']}"
              + (f"  OVER {flags}" if flags else ""))
    return paths


def build_shell(mod, spec, extra=None):
    sh = Shell(spec, merged(spec.params.get("theme")), core_top=spec.params.get("core_top", -30.0))
    if sh.theme.get("exterior"):  # rock1 exterior kit (compose/exterior.py): rim, underside and extras
        for k, v in sh.exterior().items():
            print(f"_island exterior {k}: {v}")
    else:
        sh.bluffs()
        sh.underside(**({"keels": spec.params["keels"]} if spec.params.get("keels") else {}))
    if spec.massif_levels and hasattr(mod, "massif"):
        sh.massif(mod.massif)
    if hasattr(mod, "shell_post"):  # island hook over the finished shell (e.g. per-piece exterior palettes)
        mod.shell_post(sh)
    st = sh.stats()
    for k, v in st.items():
        print(f"_island {k}: {v}")
    sh.write(extra)
    return sh


def validate(paths):
    r = subprocess.run([sys.executable, os.path.join(os.path.dirname(HERE), "validate_layout.py")] + paths,
                       capture_output=True, text=True)
    bad = 0
    for line in r.stdout.splitlines():
        if line.startswith("FAIL") or "XX" in line:
            print(line)
        if line.startswith("FAIL"):
            bad += 1
    print(f"validate_layout: {len(paths) - bad}/{len(paths)} pass")
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("island")
    ap.add_argument("--stages", nargs="*")
    ap.add_argument("--shell", action="store_true")
    ap.add_argument("--no-validate", action="store_true")
    ap.add_argument("--review", default=None)
    ap.add_argument("--views", default=None)
    ap.add_argument("--exterior", default=None,
                    help="try the rock1 exterior kit on an island that has not opted in: a family (meadow, candy, "
                         "crystal, storm); writes the layouts like any run")
    ap.add_argument("--exterior-views", default=None,
                    help="write <prefix>_side.png, _below.png and _hub.png exterior review renders")
    a = ap.parse_args()
    if a.island.lower() == "hub":
        from compose.islands import hub
        hub.build()
        # (pass 7) no seal pass on the hub: it has no open sides (holecheck 0), and hub.json is world/hub9's
        zfight.fix_island("Hub")
        if not a.no_validate:
            validate([os.path.join(os.path.dirname(HERE), "..", "..", "assets", "world", "layouts", "Hub", "hub.json")])
        return
    mod, spec = load_island(a.island)
    if a.exterior:
        from compose import exterior
        spec.params["theme"] = dict(spec.params.get("theme") or {}, exterior=exterior.preset(a.exterior))
    ids = a.stages if a.stages else ([] if a.shell else spec.stage_ids)
    paths = build_stages(mod, spec, ids) if ids else []
    if a.shell or not a.stages:
        build_shell(mod, spec, getattr(mod, "ISLAND_EXTRA", None))
    # (pass 7, holes7) seals on the open piece sides (compose/seal.py); a --stages run leaves the seals in
    # _island.json as they are: run compose/seal.py <Island> after one
    from compose import seal
    if not a.stages:
        seal.seal(spec.island, fast=True)
    # z-fighting is settled across the whole island (bluffs meet stage rims, pieces cross into the next cell)
    zfight.fix_island(spec.island)
    if not a.stages:
        seal.settle(spec.island)   # a seal zfight could not separate gives way
        from compose import sealmerge
        sealmerge.merge(spec.island)   # one mesh per cell and palette (phone cost)
        sealmerge.kit.manifest()
    if paths and not a.no_validate:
        validate(paths)
    if a.exterior_views:
        from compose import sheets
        sheets.exterior_views(spec, a.exterior_views)
    if a.views or a.review:
        from compose import sheets
        if a.views:
            sheets.stage_pngs(spec, a.stages or spec.stage_ids, a.views, getattr(mod, "SHEET_INFO", {}))
        if a.review:
            sheets.island_sheet(spec, a.review, getattr(mod, "SHEET_INFO", {}))


if __name__ == "__main__":
    main()
