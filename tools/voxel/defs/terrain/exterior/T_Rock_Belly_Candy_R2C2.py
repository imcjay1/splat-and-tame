"""Island belly cell T_Rock_Belly_Candy_R2C2: cell (2, 2) of Candy's hanging underside (candy family; see
_underside_families.py). Hung from PARAMS core_top at yaw 0 by compose/exterior.under_layout (hub: hub.py)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_families as U

META = {
    "name": "T_Rock_Belly_Candy_R2C2", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "candy",
    "palettes": U.EX.island_palettes('candy'), "voxel": 1.0, "size": (128, 220, 128), "budget": 7500,
    "texture": "shared", "collision": "none",
    "closed": ['+y', '-x', '+x', '-z', '+z'],
}


def build(g, ctx):
    U.build_belly(g, ctx, "Candy", 2, 2)
