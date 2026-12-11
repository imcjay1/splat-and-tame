"""F_FenceCorner: see _fence.py for the lattice rules (8-stud slot, post at the -X end, 3 x 3 voxel posts).
Variants A (rails / flat caps) and B (pickets / acorn finials). Kind: Corner."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _fence  # noqa: E402

KINDS = {'A': 'Corner_A', 'B': 'Corner_B'}
META = {
    "name": "F_FenceCorner",
    "category": "fence",
    "tags": ["fence", "boundary"],
    "island": "meadow",
    "islands": ["meadow", "candy"],
    "size": lambda p, tile: _fence.size_for(KINDS[p["variant"]]),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    _fence.build(g, ctx, KINDS[ctx.params["variant"]])
