#!/usr/bin/env python3
"""Decor build driver (the stock build.py/selftest.py only scan tools/voxel/defs/*.py, not subfolders).

  python3 tools/voxel/defs/decor/_run.py build [Names|Name_A ...] [--palettes meadow candy] [--check] [--size 320]
  python3 tools/voxel/defs/decor/_run.py selftest
  python3 tools/voxel/defs/decor/_run.py sheets
  python3 tools/voxel/defs/decor/_run.py vignette
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, TOOLS)
sys.path.insert(0, HERE)
from voxkit import kit  # noqa: E402

kit.DEFS = HERE  # point the stock pipeline at this folder


def _job(a):
    d, asset, params, opts = a
    try:
        return kit.build_asset(d, asset, params, **opts)
    except Exception:
        import traceback
        return {"name": asset, "error": traceback.format_exc()}


def check_even(r):
    W, H, D = r["voxels"]
    return W % 2 == 0 and D % 2 == 0


def cmd_build(argv):
    import argparse
    from concurrent.futures import ProcessPoolExecutor
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--palettes", nargs="*")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--size", type=int, default=320)
    ap.add_argument("--jobs", type=int, default=2)
    a = ap.parse_args(argv)
    jobs = []
    for d in kit.list_defs():
        for asset, params in kit.expand(d):
            if not a.names or d in a.names or asset in a.names:
                jobs.append((d, asset, params, dict(palettes=a.palettes, preview_size=a.size, write=not a.check)))
    with ProcessPoolExecutor(a.jobs) as ex:
        res = list(ex.map(_job, jobs))
    bad = 0
    for r in res:
        if "error" in r:
            bad += 1
            print(f"{r['name']:26} ERROR\n{r['error']}")
            continue
        flags = []
        if r["overBudget"]:
            flags.append("OVER BUDGET")
        if not check_even(r):
            flags.append("ODD FOOTPRINT")
        bad += bool(flags)
        print(f"{r['name']:26} {'x'.join(map(str, r['voxels'])):>12} {r['tris']:>5}/{r['budget']:<5} "
              f"vox {r['voxelCount']:>5} {' '.join(flags)}")
    print(f"{len(res)} assets, {bad} problems")
    sys.exit(1 if bad else 0)


def cmd_selftest():
    import runpy
    sys.argv = ["selftest.py"]
    runpy.run_path(os.path.join(TOOLS, "selftest.py"), run_name="__main__")


if __name__ == "__main__":
    c = sys.argv[1] if len(sys.argv) > 1 else "build"
    if c == "build":
        cmd_build(sys.argv[2:])
    elif c == "selftest":
        cmd_selftest()
    else:
        import _sheets
        _sheets.run(c, sys.argv[2:])
