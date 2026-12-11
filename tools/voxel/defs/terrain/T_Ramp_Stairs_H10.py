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
    "island": "any", "islands": ["meadow", "storm"],
    "size": (32, 2 * RISE, 2 * 20), "ground_y": 2 * RISE, "closed": ["+z"],
    "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    build_stairs(g, ctx, RISE, META["closed"])
