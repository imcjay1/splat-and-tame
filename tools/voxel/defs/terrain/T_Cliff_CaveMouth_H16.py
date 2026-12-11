"""Cliff face with a cave mouth: H16 straight wall, 16 studs wide, with a stepped stone arch around a dark recess 4 studs deep. Joins T_Cliff_Straight_H16. Face is -Z. A centred, B off-centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_cave_mouth

META = {
    "name": "T_Cliff_CaveMouth_H16", "category": "cliff", "tags": ["terrain", "cliff", "cave"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 32, 12), "ground_y": 32, "closed": ["+x", "-x", "+z"],
    "preview_tile": (3, 1), "variants": {"A": {}, "B": {}}, "budget": 1500,
    "collision": [],
}


def build(g, ctx):
    build_cave_mouth(g, ctx, 16)
