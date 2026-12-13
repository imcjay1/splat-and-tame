"""Under-rim lobe for an outer corner, 120 deep (72 x 72; island corner 8 in from -X and -Z)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_UnderRimOut_H120", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (72, 120, 72), "variants": {"A": {}, "B": {}, "C": {}, "F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}}, "budget": 5300,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_under_rim(g, ctx, "out")
