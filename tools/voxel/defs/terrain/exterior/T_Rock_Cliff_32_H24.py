"""Rim cliff, 32 wide, 24 high (exterior kit, see _exterior.py): an irregular face with buttresses, overhanging strata, caves and turfed broken ledges; face plane 8 studs behind the front, rock 12 back."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Cliff_32_H24", "category": "cliff", "tags": ["terrain", "cliff", "exterior"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (32, 24, 20), "variants": {"A": {}, "B": {}, "C": {}, "F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}}, "budget": 1950,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_rim_cliff(g, ctx, "straight")
