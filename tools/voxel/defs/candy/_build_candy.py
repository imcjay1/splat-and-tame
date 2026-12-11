#!/usr/bin/env python3
"""Build the Sugar Shelf (candy) kit.  From the repo root:

  python3 tools/voxel/defs/candy/_build_candy.py                 # build every candy def
  python3 tools/voxel/defs/candy/_build_candy.py Lollipop_M      # defs or asset names
  python3 tools/voxel/defs/candy/_build_candy.py --check         # in memory, tris and budgets only
  python3 tools/voxel/defs/candy/_build_candy.py --selftest      # voxkit selftest over the candy defs
  python3 tools/voxel/defs/candy/_build_candy.py --sheets        # contact sheets + vignette (after a build)

voxkit only scans tools/voxel/defs/*.py, so this runner points it at tools/voxel/defs/candy/ for the run and fixes
the `def` path written into each entry. (If kit.py learns about sub-folders, this file can go.)
"""
import argparse
import glob
import json
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, TOOLS)
sys.path.insert(0, HERE)
from voxkit import kit  # noqa: E402

kit.DEFS = HERE


def _job(args):
    d, asset, params, opts = args
    try:
        return kit.build_asset(d, asset, params, **opts)
    except Exception as e:
        import traceback
        return {"name": asset, "error": f"{e}\n{traceback.format_exc()}"}


def fix_entries(names):
    for n in names:
        p = os.path.join(kit.KIT, "entries", f"{n}.json")
        if os.path.exists(p):
            e = json.load(open(p))
            if "/defs/candy/" not in e["def"]:
                e["def"] = e["def"].replace("tools/voxel/defs/", "tools/voxel/defs/candy/")
                json.dump(e, open(p, "w"), indent=2)
                open(p, "a").write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--sheets", action="store_true")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    a = ap.parse_args()
    if a.selftest:
        sys.argv = ["selftest"]
        sys.path.insert(0, TOOLS)
        import selftest
        selftest.main()
        return
    if a.sheets:
        import _sheets
        _sheets.main()
        return
    jobs = []
    for d in kit.list_defs():
        for asset, params in kit.expand(d):
            if not a.names or d in a.names or asset in a.names:
                jobs.append((d, asset, params, dict(write=not a.check)))
    if not jobs:
        sys.exit("no matching defs")
    t0 = time.perf_counter()
    if a.jobs > 1 and len(jobs) > 1:
        with ProcessPoolExecutor(a.jobs) as ex:
            res = list(ex.map(_job, jobs))
    else:
        res = [_job(j) for j in jobs]
    bad = 0
    tot = 0
    print(f"{'asset':26} {'voxels':>12} {'studs':>14} {'tris':>6} {'budget':>6}")
    for r in res:
        if "error" in r:
            bad += 1
            print(f"{r['name']:26} ERROR {r['error']}")
            continue
        f = r["footprintStuds"]
        flag = "  OVER BUDGET" if r["overBudget"] else ""
        bad += r["overBudget"]
        tot += r["tris"]
        print(f"{r['name']:26} {'x'.join(map(str, r['voxels'])):>12} {f[0]:g}x{f[2]:g}x{f[1]:g} {r['tris']:>6} {r['budget']:>6}{flag}")
    print(f"{len(res)} meshes, {tot} tris total, {time.perf_counter() - t0:.1f} s")
    if not a.check:
        fix_entries([r["name"] for r in res if "error" not in r])
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
