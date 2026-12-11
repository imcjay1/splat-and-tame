"""Grass slope 1:2, 16 x 16 studs, valley corner: ramps on -X and -Z, high on +X and +Z. Walkable top climbs 8 studs over 16; art is 1-stud steps, collision should be the wedge in META. Variants A (clean) and B (wobbled step lines, stones)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_slope

META = {
    "name": "T_Slope_1in2_CornerIn", "category": "tile", "tags": ["terrain", "slope", "walkable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 24, 32), "ground_y": 24, "closed": ["-x", "-z"],
    "preview_tile": (2, 2), "variants": {"A": {}, "B": {}}, "budget": 900,
    "collision": [{'shape': 'box', 'size': [16, 4, 16], 'centre': [0, 2, 0], 'note': 'plus per-corner wedges: use the straight slope wedge rotated, or a box at mid-height (corner is low-poly only in art)'}],
}


def build(g, ctx):
    build_slope(g, ctx, 8, "inner")
