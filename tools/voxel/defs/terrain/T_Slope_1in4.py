"""Grass slope 1:4, 16 x 16 studs, rises along +Z, low edge flush with T_Ground_Flat. Walkable top climbs 4 studs over 16; art is 1-stud steps, collision should be the wedge in META. Variants A (clean) and B (wobbled step lines, stones)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_slope

META = {
    "name": "T_Slope_1in4", "category": "tile", "tags": ["terrain", "slope", "walkable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 16, 32), "ground_y": 16, "closed": ["+x", "-x"],
    "preview_tile": (3, 1), "variants": {"A": {}, "B": {}, "C": {"caps": ["-x"], "meta": {"closed": ["+x"]}}, "D": {"caps": ["+x"], "meta": {"closed": ["-x"]}}, "E": {"caps": ["-x", "+x"], "meta": {"closed": []}}}, "budget": 900,
    "collision": [{'shape': 'wedge', 'size': [16, 4, 16], 'centre': [0, 6.0, 0]}, {'shape': 'box', 'size': [16, 4, 16], 'centre': [0, 2, 0]}],
}


def build(g, ctx):
    build_slope(g, ctx, 4, "straight")
