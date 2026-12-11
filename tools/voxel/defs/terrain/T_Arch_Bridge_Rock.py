"""Natural rock arch bridge: 32 studs long, 8 wide, deck 12 studs up (flush with a Cliff_H8 top). Walkable grass deck on a stepped arch; piers at both ends."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_arch_bridge

META = {
    "name": "T_Arch_Bridge_Rock", "category": "bridge", "tags": ["terrain", "bridge", "arch", "walkable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (64, 24, 16), "ground_y": 24, "closed": [],
    "preview_tile": None, "variants": {"A": {}, "B": {}}, "budget": 2500,
    "collision": [{'shape': 'box', 'size': [32, 3, 8], 'centre': [0, 10.5, 0], 'note': 'deck'}, {'shape': 'box', 'size': [4, 12, 8], 'centre': [-14, 6, 0]}, {'shape': 'box', 'size': [4, 12, 8], 'centre': [14, 6, 0]}],
}


def build(g, ctx):
    build_arch_bridge(g, ctx)
