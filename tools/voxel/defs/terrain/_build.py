#!/usr/bin/env python3
"""Build or self-test the terrain and sky defs, which live in subfolders the shared build.py does not scan.

  python3 tools/voxel/defs/terrain/_build.py                       # build every terrain and sky def
  python3 tools/voxel/defs/terrain/_build.py T_Ground_Flat --check  # any build.py flags work
  python3 tools/voxel/defs/terrain/_build.py --selftest             # mesher/seam checks for these defs only

It points voxkit.kit at tools/voxel/defs/terrain and tools/voxel/defs/sky, then hands over to build.py unchanged.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(os.path.dirname(HERE))
DIRS = [HERE, os.path.join(os.path.dirname(HERE), "sky")]
sys.path.insert(0, TOOLS)
sys.path.insert(0, HERE)

from voxkit import kit  # noqa: E402


def _find(name):
    for d in DIRS:
        p = os.path.join(d, f"{name}.py")
        if os.path.exists(p):
            return d
    raise FileNotFoundError(name)


def list_defs():
    out = []
    for d in DIRS:
        if os.path.isdir(d):
            out += [f[:-3] for f in os.listdir(d) if f.endswith(".py") and not f.startswith("_")]
    return sorted(out)


_orig_load = kit.load_def


def load_def(name):
    kit.DEFS = _find(name)
    try:
        return _orig_load(name)
    finally:
        pass


kit.list_defs = list_defs
kit.load_def = load_def

if __name__ == "__main__":
    if "--selftest" in sys.argv:
        sys.argv.remove("--selftest")
        import selftest
        selftest.main()
    else:
        import build
        build.main()
