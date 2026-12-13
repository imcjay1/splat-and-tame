"""Floating rock fragment L: A turfed cone, B twin point, C broken slab, D leaning shard."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Fragment_L", "category": "cliff", "tags": ["terrain", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (24, 28, 24), "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 3000,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_fragment(g, ctx)
