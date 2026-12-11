#!/usr/bin/env python3
"""Build kit assets: defs -> meshes, textures, previews, entries, manifest.

  python3 tools/voxel/build.py                  # every def in tools/voxel/defs
  python3 tools/voxel/build.py GrassTile Tree   # just these defs (or asset names such as RockCluster_A)
  python3 tools/voxel/build.py --jobs 2 --obj   # parallel, plus OBJ/MTL in tools/voxel/build/ (git-ignored)
  python3 tools/voxel/build.py --palettes meadow candy   # override the def's palette list
  python3 tools/voxel/build.py --check          # build in memory only, report tris/budget, write nothing
  python3 tools/voxel/build.py --contact assets/kit/previews/contact_v1.png
  python3 tools/voxel/build.py --manifest-only  # merge assets/kit/entries/*.json into assets/kit/manifest.json
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from voxkit import kit  # noqa: E402


def _job(args):
    def_name, asset, params, opts = args
    try:
        return kit.build_asset(def_name, asset, params, **opts)
    except Exception as e:  # keep the batch going; report at the end
        import traceback
        return {"name": asset, "error": f"{e}\n{traceback.format_exc()}"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    ap.add_argument("--voxel", type=float, default=None, help="studs per voxel (default kit_config.json)")
    ap.add_argument("--palettes", nargs="*", default=None)
    ap.add_argument("--obj", action="store_true")
    ap.add_argument("--check", action="store_true", help="build in memory, write nothing")
    ap.add_argument("--size", type=int, default=None, help="preview size in px")
    ap.add_argument("--contact", default=None, help="write a contact sheet PNG of the built assets")
    ap.add_argument("--contact-palette", default=None)
    ap.add_argument("--manifest-only", action="store_true", help="just merge entries into manifest.json")
    a = ap.parse_args()
    if a.manifest_only:
        m = kit.manifest()
        print(f"manifest: {len(m['assets'])} assets -> assets/kit/manifest.json")
        return

    jobs = []
    for d in kit.list_defs():
        for asset, params in kit.expand(d):
            if not a.names or d in a.names or asset in a.names:
                jobs.append((d, asset, params, dict(voxel=a.voxel, palettes=a.palettes, obj=a.obj,
                                                    preview_size=a.size, write=not a.check)))
    if not jobs:
        sys.exit("no matching defs")
    t0 = time.perf_counter()
    if a.jobs > 1 and len(jobs) > 1:
        with ProcessPoolExecutor(a.jobs) as ex:
            results = list(ex.map(_job, jobs))
    else:
        results = [_job(j) for j in jobs]
    wall = time.perf_counter() - t0

    bad = 0
    print(f"{'asset':24} {'voxels':>14} {'tris':>6} {'budget':>6} {'atlas':>10} {'mesh s':>7} {'bake s':>7} {'rend s':>7}")
    for r in results:
        if "error" in r:
            bad += 1
            print(f"{r['name']:24} ERROR {r['error']}")
            continue
        t = r["timings"]
        flag = "  OVER BUDGET" if r["overBudget"] else ""
        at = f"{r['atlas']['width']}x{r['atlas']['height']}/{r['atlas']['texelsPerVoxel']}"
        print(f"{r['name']:24} {'x'.join(map(str, r['voxels'])):>14} {r['tris']:>6} {r['budget']:>6} {at:>10} "
              f"{t['mesh']:>7.3f} {t['bake']:>7.3f} {t['render']:>7.3f}{flag}")
        bad += r["overBudget"]
    print(f"{len(results)} assets in {wall:.1f} s wall")
    if not a.check:
        m = kit.manifest()
        print(f"manifest: {len(m['assets'])} assets -> assets/kit/manifest.json")
    if a.contact and not a.check:
        from PIL import Image
        from voxkit import render
        items = []
        for r in results:
            if "error" in r:
                continue
            p = a.contact_palette or r["palettes"][0]
            f = r["files"].get(f"preview:{p}") or r["files"][f"preview:{r['palettes'][0]}"]
            items.append((f"{r['name']}  {r['tris']} tris  {r['footprintStuds'][0]:g}x{r['footprintStuds'][2]:g} studs",
                          Image.open(os.path.join(kit.REPO, f))))
        sheet = render.contact_sheet(items, cols=4, title="Splat and Tame voxel kit: proof batch v1 (scale block = 2x5 stud player)")
        out = a.contact if os.path.isabs(a.contact) else os.path.join(kit.REPO, a.contact)
        sheet.save(out, optimize=True)
        print(f"contact sheet -> {os.path.relpath(out, kit.REPO)}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
