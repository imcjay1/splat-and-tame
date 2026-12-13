"""Turf lip for T_Rock_CornerIn_*: follows its fillet."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_LipIn", "category": "cliff", "tags": ["terrain", "rim", "exterior", "lip", "corner", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 0.5, "size": (56, 12, 56), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 1700,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_lip(g, ctx, "in")
