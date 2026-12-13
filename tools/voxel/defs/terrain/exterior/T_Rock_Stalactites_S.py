"""Stalactite cluster S: a cap that tucks into the surface above and 4 to 8 hanging cones."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Stalactites_S", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (16, 24, 16), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 500,
    "texture": "unique", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_stalactites(g, ctx)
