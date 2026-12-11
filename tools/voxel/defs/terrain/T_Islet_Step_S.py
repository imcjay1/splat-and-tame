"""Stepping islet S: a small walkable floating rock, grass top of about 9 studs across over a stepped cone. Top at 8 studs. Collision: one cylinder or box under the top."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_islet

META = {
    "name": "T_Islet_Step_S", "category": "rock", "tags": ["terrain", "islet", "walkable", "sky"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (20, 16, 20), "ground_y": 16, "closed": [],
    "preview_tile": None, "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 700,
    "collision": [{'shape': 'cylinder', 'size': [8, 3, 8], 'centre': [0, 6.5, 0]}],
}


def build(g, ctx):
    build_islet(g, ctx, 4.3, 8)
