"""Ground tile: 16 x 16 studs, 4 thick, walkable top at 4 studs (fine row 8); low bumps rise one half-stud above that.
Two-voxel grass cap over soil with layered soft value patches (light, shade and clover tones that wrap at the tile edge),
flower specks from the flower roles and, on some variants, a few rounded half-stud bumps that catch the light. There are
no dips (they read as dark specks). Eight variants A to H so a 3x3 patch never repeats visibly; D is relief-free and
flower-free, the one to lay under path overlays. All four sides closed: neighbours hide them."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_ground

META = {
    "name": "T_Ground_Flat", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 9, 32), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "preview_tile": (3, 3), "budget": 500,
    "variants": {
        "A": {"bumps": 3, "flowers": 5, "tone": "mixed"},
        "B": {"bumps": 4, "flowers": 0, "tone": "shade"},
        "C": {"bumps": 0, "flowers": 14, "tone": "light", "clusters": 3},
        "D": {"bumps": 0, "flowers": 0, "tone": "mixed"},
        "E": {"bumps": 2, "flowers": 3, "tone": "clover"},
        "F": {"bumps": 3, "flowers": 8, "tone": "light", "clusters": 2},
        "G": {"bumps": 5, "flowers": 0, "tone": "mixed"},
        "H": {"bumps": 1, "flowers": 6, "tone": "shade", "clusters": 2},
    },
}


def build(g, ctx):
    build_ground(g, ctx, **{k: v for k, v in ctx.params.items() if k != "variant"})
