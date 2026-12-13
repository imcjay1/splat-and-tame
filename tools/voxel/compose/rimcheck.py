#!/usr/bin/env python3
"""Rim sweep (silhouette3, review pass 3 item 6d): lips and rock that hang in the air on an island's outer rim.

  python3 tools/voxel/compose/rimcheck.py [Island ...]     # default: Meadow Candy Crystal Storm; exit 1 on findings

- unsupported: a straight turf lip with more than 3 studs that no cliff, headland, buttress or corner piece holds up;
- step overruns: a lip or cliff running into the last 16 studs before a rim step (past the step cap's rounded corner);
- orphan hangs: a rim hang whose lip is gone (dropped under a stage's riser), left hanging mid-face.
"""
from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from compose import exterior as X  # noqa: E402
from compose.cli import load_island  # noqa: E402


def main(islands) -> int:
    bad = 0
    for isl in islands:
        _mod, spec = load_island(isl)
        P = X._island_pieces(spec)
        found = {"unsupported": X.lip_gaps(P), "step overruns": X.step_overruns(spec, P),
                 "orphan hangs": X.orphan_hangs(P)}
        n = sum(len(v) for v in found.values())
        bad += n
        print(f"{isl}: " + ("ok" if not n else "; ".join(f"{k} {len(v)}: {v[:4]}" for k, v in found.items() if v)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or ["Meadow", "Candy", "Crystal", "Storm"]))
