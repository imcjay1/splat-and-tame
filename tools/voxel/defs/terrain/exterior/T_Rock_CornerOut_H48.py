"""Rim cliff outer corner, 48 high: a rounded bulge that covers the square island corner (24 x 24 box, corner point 8 in from -X and -Z; straights attach 16 studs from it)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_CornerOut_H48", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "corner"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (24, 48, 24), "variants": {"A": {}, "B": {}, "C": {}, "F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}}, "budget": 3200,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_rim_cliff(g, ctx, "out")
