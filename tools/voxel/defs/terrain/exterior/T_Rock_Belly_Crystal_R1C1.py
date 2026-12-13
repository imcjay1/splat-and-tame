"""Island belly cell T_Rock_Belly_Crystal_R1C1: cell (1, 1) of Crystal's hanging underside (crystal family; see
_underside_families.py). Hung from PARAMS core_top at yaw 0 by compose/exterior.under_layout (hub: hub.py)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_families as U

META = {
    "name": "T_Rock_Belly_Crystal_R1C1", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "crystal",
    "palettes": U.EX.island_palettes('crystal'), "voxel": 1.0, "size": (128, 220, 128), "budget": 7500,
    "texture": "shared", "collision": "none",
    "closed": ['+y', '-x', '+x', '-z', '+z'],
}


def build(g, ctx):
    U.build_belly(g, ctx, "Crystal", 1, 1)
