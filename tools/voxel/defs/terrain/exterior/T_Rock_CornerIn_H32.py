"""Rim cliff inner corner, 32 high: a filleted cove (28 x 28 box, inside corner 16 in from -X and -Z; straights attach 16 studs from it)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_CornerIn_H32", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "corner"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (28, 32, 28), "variants": {"A": {}, "B": {}, "C": {}, "F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}}, "budget": 2450,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_rim_cliff(g, ctx, "in")
