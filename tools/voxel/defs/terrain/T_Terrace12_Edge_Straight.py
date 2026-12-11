"""True terrace, +12 studs: a stepped grass bank (one stud of setback per two rows, grass on every step, rock risers) between two ground levels, not a wall. Face -Z; ends carry the same profile so edge, corner-out and corner-in join. Rotate in 90 degree steps."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_terrace, PAL4

META = {
    "name": "T_Terrace12_Edge_Straight", "category": "cliff", "tags": ["terrain", "terrace", "walkable", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (16, 12, 8), "ground_y": 12, "closed": ["+x", "-x", "+z"],
    "variants": {"A": {}, "B": {}}, "budget": 900,
}


def build(g, ctx):
    build_terrace(g, ctx, "straight", 12)
