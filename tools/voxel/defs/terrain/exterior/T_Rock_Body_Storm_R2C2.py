"""Island body cell T_Rock_Body_Storm_R2C2: cell (2, 2) of Storm's deep rock body (storm; _underside_body.py). Hung at
yaw 0 by compose/exterior.under_layout (hub: hub.py rock_edge)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_body as U

META = {
    "name": "T_Rock_Body_Storm_R2C2", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "storm",
    "palettes": U.EX.island_palettes('storm'), "voxel": 1.0, "size": (168, 364, 168), "budget": 10000,
    "texture": "shared", "collision": "none",
    "closed": ['+y', '-x', '+x', '-z', '+z'],
}


def build(g, ctx):
    U.build_cell(g, ctx, "Storm", 2, 2)
