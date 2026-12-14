"""Island body cell T_Rock_Body_Crystal_R1C1: cell (1, 1) of Crystal's deep rock body (crystal; _underside_body.py). Hung at
yaw 0 by compose/exterior.under_layout (hub: hub.py rock_edge)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_body as U

META = {
    "name": "T_Rock_Body_Crystal_R1C1", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "crystal",
    "palettes": U.EX.island_palettes('crystal'), "voxel": 1.0, "size": (226, 389, 226), "budget": 10000,
    "texture": "shared", "collision": "none",
    "closed": ['+y', '-x', '+x', '-z', '+z'],
}


def build(g, ctx):
    U.build_cell(g, ctx, "Crystal", 1, 1)
