"""Floating rock fragment M: a turfed cap over a lumpy body that tapers to a point (B: two points)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Fragment_M", "category": "cliff", "tags": ["terrain", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (16, 18, 16), "variants": {"A": {}, "B": {}}, "budget": 1350,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_fragment(g, ctx)
