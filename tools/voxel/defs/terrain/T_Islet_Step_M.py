"""Stepping islet M: a small walkable floating rock, grass top of about 13 studs across over a stepped cone. Top at 10 studs. Collision: one cylinder or box under the top."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_islet

META = {
    "name": "T_Islet_Step_M", "category": "rock", "tags": ["terrain", "islet", "walkable", "sky"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (28, 20, 28), "ground_y": 20, "closed": [],
    "preview_tile": None, "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 700,
    "collision": [{'shape': 'cylinder', 'size': [12, 3, 12], 'centre': [0, 8.5, 0]}],
}


def build(g, ctx):
    build_islet(g, ctx, 6.3, 10)
