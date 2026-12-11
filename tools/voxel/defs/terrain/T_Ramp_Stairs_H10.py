"""Stairs for gate passages: 16 studs wide, 20 long, rising 10 studs along +Z in 1-stud steps (run 2). Walkable top at
10 studs. Stone with a lit tread and shaded riser per step; variant A has grass trim, B cobble treads between stone kerbs.
Art does not collide: the orchestrator should give the passage a step-shaped or wedge collider (one box per step is 
exact; a single box would be a block)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_stairs

RISE = 10
META = {
    "name": "T_Ramp_Stairs_H10", "category": "tile", "tags": ["terrain", "stairs", "ramp"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 2 * RISE, 2 * 20), "ground_y": 2 * RISE, "closed": ["+z"],
    "variants": {"A": {}, "B": {}},
    # one box per step (studs, about the pivot): the exact walkable collider; or use one wedge 16 x 10 x 20 rising along +Z
    "collision": [{'shape': 'box', 'size': [16, 1, 2], 'centre': [0, 0.5, -9]}, {'shape': 'box', 'size': [16, 2, 2], 'centre': [0, 1.0, -7]}, {'shape': 'box', 'size': [16, 3, 2], 'centre': [0, 1.5, -5]}, {'shape': 'box', 'size': [16, 4, 2], 'centre': [0, 2.0, -3]}, {'shape': 'box', 'size': [16, 5, 2], 'centre': [0, 2.5, -1]}, {'shape': 'box', 'size': [16, 6, 2], 'centre': [0, 3.0, 1]}, {'shape': 'box', 'size': [16, 7, 2], 'centre': [0, 3.5, 3]}, {'shape': 'box', 'size': [16, 8, 2], 'centre': [0, 4.0, 5]}, {'shape': 'box', 'size': [16, 9, 2], 'centre': [0, 4.5, 7]}, {'shape': 'box', 'size': [16, 10, 2], 'centre': [0, 5.0, 9]}], "budget": 600,
}


def build(g, ctx):
    build_stairs(g, ctx, RISE, META["closed"])
