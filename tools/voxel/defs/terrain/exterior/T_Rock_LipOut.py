"""Turf lip for T_Rock_CornerOut_*: follows its rounded bulge."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_LipOut", "category": "cliff", "tags": ["terrain", "rim", "exterior", "lip", "corner", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 0.5, "size": (48, 12, 48), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 1150,
    "texture": "unique", "collision": "none",
}


def build(g, ctx):
    X.build_lip(g, ctx, "out")
