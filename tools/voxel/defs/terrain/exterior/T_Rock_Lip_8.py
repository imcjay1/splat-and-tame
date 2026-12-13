"""Turf lip, 8 wide (0.5-stud tier): a mat over the ground edge and a roll overhanging the cliff by 1.5 to 3 studs with drips. Top 6 above the pivot: place at floor - 5.5."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Lip_8", "category": "cliff", "tags": ["terrain", "rim", "exterior", "lip", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 0.5, "size": (16, 12, 12), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 600,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_lip(g, ctx, "straight")
