"""Island body cell T_Rock_Body_Hub_R1C1: cell (1, 1) of Hub's deep rock body (hub; _underside_body.py). Hung at
yaw 0 by compose/exterior.under_layout (hub: hub.py rock_edge)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _underside_body as U

META = {
    "name": "T_Rock_Body_Hub_R1C1", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "any",
    "palettes": ["hub"], "voxel": 1.0, "size": (160, 228, 160), "budget": 10000,
    "texture": "shared", "collision": "none",
    "closed": ['+y', '-x', '-z'],
}


def build(g, ctx):
    U.build_cell(g, ctx, "Hub", 1, 1)
