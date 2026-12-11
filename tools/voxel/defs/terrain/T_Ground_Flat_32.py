"""Ground tile, 32 x 32 studs, 4 thick, walkable top at 4 studs: the large version of T_Ground_Flat for layouts (about half the triangles per area). Layered soft value patches that wrap at the edge, flower specks and clusters, rounded half-stud hummocks. Variants A to F; D is flat and flower-free for path overlays. Four sides closed."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_ground32, PAL4

META = {
    "name": "T_Ground_Flat_32", "category": "tile", "tags": ["terrain", "ground", "walkable", "tileable"],
    "island": "any", "palettes": PAL4, "voxel": 0.5,
    "size": (64, 9, 64), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"],
    "variants": {"A": {"bumps": 8, "flowers": 14, "tone": "mixed"}, "B": {"bumps": 10, "flowers": 0, "tone": "shade"}, "C": {"bumps": 0, "flowers": 40, "tone": "light", "clusters": 8}, "D": {"bumps": 0, "flowers": 0, "tone": "mixed"}, "E": {"bumps": 6, "flowers": 8, "tone": "clover", "clusters": 3}, "F": {"bumps": 9, "flowers": 22, "tone": "light", "clusters": 5}}, "budget": 1500,
    "preview_tile": (2, 2),
}


def build(g, ctx):
    build_ground32(g, ctx, **{k: v for k, v in ctx.params.items() if k != "variant"})
