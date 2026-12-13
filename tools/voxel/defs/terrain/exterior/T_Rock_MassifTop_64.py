"""Massif quarter for exterior islands: 64 x 64 turf top, border at exactly 16 (A, B) or 28 (C, D) above the pivot, rolling with mossy outcrops, sides closed (rock walls do every rise). Replaces T_Massif_Mass_64 there."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_MassifTop_64", "category": "cliff", "tags": ["terrain", "massif", "exterior", "solid"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (64, 40, 64), "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 1400,
    "texture": "unique",
    "closed": ["+x", "-x", "+z", "-z"], "max_col_boxes": 24,
}


def build(g, ctx):
    X.build_massif_top(g, ctx)
