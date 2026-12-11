"""Underside tip: a 16 x 16 stud stalactite, 40 studs long, stepping in rings to a point. Top (closed) hangs under a flat
terrace of an underside chunk. A is a straight taper, B a stubby one, C a long needle."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_underside_tip

META = {
    "name": "T_Underside_Tip", "category": "cliff", "tags": ["terrain", "underside"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 80, 32), "ground_y": None, "closed": ["+y"],
    "variants": {"A": {}, "B": {}, "C": {}}, "budget": 1500,
}


def build(g, ctx):
    build_underside_tip(g, ctx)
