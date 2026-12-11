"""Long cliff face, H24: 64 studs wide in ONE piece (1-stud tier), 6 deep. Runs of notches and buttresses are 4 to 10 studs wide, so a long bluff does not repeat a 16-stud brick pattern; both ends carry the canonical profile of T_Cliff_Straight_H24, so it joins the 16-wide pieces and the corners. Variants A to D use different rhythms."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_tall_cliff, PAL4

META = {
    "name": "T_Cliff_Straight_64_H24", "category": "cliff", "tags": ["terrain", "cliff", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (64, 24, 6), "ground_y": 24, "closed": ["+x", "-x", "+z"],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 3000,
}


def build(g, ctx):
    build_tall_cliff(g, ctx, "straight", 24, seg=(4, 10))
