#!/usr/bin/env python3
"""Runner for the crystal and storm defs, which live in subfolders that kit.list_defs() does not scan.

It patches kit.list_defs in-process (no shared file is edited), then calls the normal build.py / selftest.py, so
the output is byte-for-byte what the stock pipeline writes. Run from the repo root:

  python3 tools/voxel/defs/crystal/_runner.py build crystal            # every crystal def
  python3 tools/voxel/defs/crystal/_runner.py build storm X_Geode_Split   # named defs only
  python3 tools/voxel/defs/crystal/_runner.py check all                # tris and budgets, writes nothing
  python3 tools/voxel/defs/crystal/_runner.py selftest all             # mesher, GLB and pivot checks
  python3 tools/voxel/defs/crystal/_runner.py contact crystal          # assets/kit/previews/contact_crystal_v1.png
  python3 tools/voxel/defs/crystal/_runner.py vignette crystal         # scene renders (vignette_crystal_*.png)

Suggested patch for kit.list_defs so the stock build.py and selftest.py see the subfolders (orchestrator):
  for sub in ("crystal", "storm"): names += [f"{sub}/{f[:-3]}" for f in os.listdir(os.path.join(DEFS, sub)) if ...]
"""
from __future__ import annotations

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFS = os.path.dirname(HERE)
TOOLS = os.path.dirname(DEFS)
REPO = os.path.dirname(os.path.dirname(TOOLS))
sys.path.insert(0, TOOLS)

from voxkit import kit  # noqa: E402

SETS = ("crystal", "storm")


def defs_in(sets, names=()):
    out = []
    for s in sets:
        d = os.path.join(DEFS, s)
        for f in sorted(os.listdir(d)):
            if f.endswith(".py") and not f.startswith("_"):
                base = f[:-3]
                if not names or base in names or any(base == n or base.startswith(n + "_") for n in names):
                    out.append(f"{s}/{base}")
    return out


def patch(sets, names=()):
    chosen = defs_in(sets, names)
    kit.list_defs = lambda: chosen  # type: ignore[assignment]
    return chosen


def parse(argv):
    which = argv[0] if argv else "all"
    sets = SETS if which == "all" else (which,)
    names = [a for a in argv[1:] if not a.startswith("-")]
    flags = [a for a in argv[1:] if a.startswith("-")]
    return sets, names, flags


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cmd = sys.argv[1]
    sets, names, flags = parse(sys.argv[2:])
    chosen = patch(sets, names)
    if not chosen:
        sys.exit("no matching defs")
    if cmd in ("build", "check"):
        import build
        sys.argv = ["build.py"] + (["--check"] if cmd == "check" else []) + flags + ["--jobs", "2"] + \
            [d for d in chosen]
        # build.py matches names against the def name or asset name; the def names here are "set/Name"
        build.main()
    elif cmd == "selftest":
        import selftest
        selftest.main()
    elif cmd == "contact":
        sys.path.insert(0, HERE)
        import _sheets
        _sheets.contact(sets[0] if len(sets) == 1 else "all")
    elif cmd == "sheets":
        sys.path.insert(0, HERE)
        import _scenes
        for st in sets:
            _scenes.sheets(st)
    elif cmd == "vignette":
        sys.path.insert(0, HERE)
        import _scenes
        for st in sets:
            _scenes.run(st, names)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
