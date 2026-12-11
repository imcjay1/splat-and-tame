#!/usr/bin/env python3
"""Build driver for the structures and hub defs (kit.list_defs only looks at defs/*.py, not sub-folders).

  python3 tools/voxel/defs/structures/_build.py                 # every def in defs/structures and defs/hub
  python3 tools/voxel/defs/structures/_build.py Bridge Fence    # defs or assets whose name contains these words
  python3 tools/voxel/defs/structures/_build.py --check         # in memory only
Per-def extras beyond the normal META: "voxel" (studs per voxel, for F-tier pieces at 0.25), "sockets" (written to
defs/structures/_sockets.json so layout builders can read attach points, blank sign faces and so on).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
VOX = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, VOX)
from voxkit import kit  # noqa: E402

FOLDERS = ("structures", "hub")


def discover():
    out = []
    for f in FOLDERS:
        d = os.path.join(kit.DEFS, f)
        for fn in sorted(os.listdir(d)):
            if fn.endswith(".py") and not fn.startswith("_"):
                out.append(f"{f}/{fn[:-3]}")
    return out


def _job(a):
    d, asset, params, opts = a
    try:
        return kit.build_asset(d, asset, params, **opts)
    except Exception as e:
        import traceback
        return {"name": asset, "error": f"{e}\n{traceback.format_exc()}"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--palettes", nargs="*")
    ap.add_argument("--size", type=int, default=None)
    a = ap.parse_args()
    jobs, sockets = [], {}
    for d in discover():
        mod = kit.load_def(d)
        for asset, params in kit.expand(d):
            if a.names and not any(n in asset or n in d for n in a.names):
                continue
            meta = dict(mod.META)
            vox = params.get("voxel", meta.get("voxel"))
            opts = dict(voxel=vox, palettes=a.palettes, preview_size=a.size, write=not a.check)
            jobs.append((d, asset, params, opts))
            sk = meta.get("sockets")
            if sk:
                sockets[asset] = sk(params) if callable(sk) else sk
    t0 = time.perf_counter()
    if a.jobs > 1 and len(jobs) > 1:
        with ProcessPoolExecutor(a.jobs) as ex:
            res = list(ex.map(_job, jobs))
    else:
        res = [_job(j) for j in jobs]
    bad = 0
    print(f"{'asset':26} {'voxels':>12} {'studs':>14} {'tris':>6} {'budget':>6} {'atlas':>9}")
    for r in res:
        if "error" in r:
            bad += 1
            print(f"{r['name']:26} ERROR {r['error']}")
            continue
        f = r["footprintStuds"]
        flag = "  OVER BUDGET" if r["overBudget"] else ""
        at = f"{r['atlas']['width']}x{r['atlas']['height']}/{r['atlas']['texelsPerVoxel']}"
        print(f"{r['name']:26} {'x'.join(map(str, r['voxels'])):>12} {f[0]:g}x{f[2]:g}x{f[1]:g}".ljust(55)
              + f" {r['tris']:>6} {r['budget']:>6} {at:>9}{flag}")
        bad += r["overBudget"]
    print(f"{len(res)} assets in {time.perf_counter() - t0:.1f} s")
    if not a.check and sockets and not a.names:
        with open(os.path.join(HERE, "_sockets.json"), "w") as f:
            json.dump(sockets, f, indent=1)
            f.write("\n")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
