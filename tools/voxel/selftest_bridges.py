#!/usr/bin/env python3
"""Self-test for validate_layout.bridge_deck (world/bridges4, 13 Dec 2026): a flat deck passes, a plank-stepped deck,
a lip at an end, a hole, a low beam and a too-narrow bridge fail. python3 tools/voxel/selftest_bridges.py"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import validate_layout as V  # noqa: E402
from voxkit.reach import Col  # noqa: E402


def box(c, s, **kw):
    c, s = np.array(c, float), np.array(s, float)
    return Col(c - s / 2, c + s / 2, **kw)


def run():
    ground = [box([0, -1, -20], [40, 2, 20]), box([0, -1, 52], [40, 2, 20])]   # banks, top 0, z -30..-10 and 42..62
    flat = ground + [box([0, -1, 16], [12, 2, 52])]                           # deck z -10..42, top 0
    cases = {
        "flat": (flat, 12, None, 10, True),
        "planks 0.25 up": (ground + [box([0, -1, 16], [12, 2, 52])]
                           + [box([0, 0.125, z], [12, 0.25, 1]) for z in range(-8, 42, 3)], 12, None, 10, False),
        "lip at the end": (ground + [box([0, -0.5, 16], [12, 3, 52])], 12, None, 10, False),
        "hole": (ground + [box([0, -1, 2], [12, 2, 24]), box([0, -1, 34], [12, 2, 16])], 12, None, 10, False),
        "low beam": (flat + [box([0, 3, 16], [12, 1, 1], group="prop")], 12, None, 10, False),
        "narrow": (ground + [box([0, -1, 16], [8, 2, 52])], 8, None, 10, False),
        "wide span, 16 mouth": (ground + [box([0, -1, 16], [20, 2, 52])], 20, 16, 16, True),
    }
    bad = 0
    for name, (cols, w, mouth, mn, want) in cases.items():
        ok, msg = V.bridge_deck(cols, [0, 0, -10], [0, 0, 42], w, mouth, mn)
        good = ok == want
        bad += not good
        print(f"{'ok ' if good else 'BAD'} {name}: {'pass' if ok else 'fail'} ({msg})")
    print(f"selftest_bridges: {len(cases) - bad}/{len(cases)}")
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
