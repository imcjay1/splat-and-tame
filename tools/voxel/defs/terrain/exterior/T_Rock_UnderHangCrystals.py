"""Underside dressing, 16 x 16 (0.5-stud tier): a crystal cluster with glowing tips (Crystal), hung from a lobe or core tip."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_UnderHangCrystals", "category": "cliff", "tags": ["terrain", "underside", "exterior", "decor", "floating"], "island": "crystal", "palettes": X.island_palettes('crystal'),
    "voxel": 0.5, "size": (32, 48, 32), "variants": {"A": {}, "B": {}}, "budget": 2250,
    "texture": "shared", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_under_hang(g, ctx, "crystals")
