"""Central massif block, 32 x 32 x 32 studs: terraced rock mound with grass-capped ledges, 14 (A, B) or 22 (C, D) studs high on every border
so same-class blocks join (mixing classes makes a cliff), rising to 32 in the middle. Sides open (the massif perimeter is visible). A to D move the peak."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_massif

META = {
    "name": "T_Massif_Block_32", "category": "cliff", "tags": ["terrain", "massif", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (64, 64, 64), "ground_y": None, "closed": [],
    "preview_tile": (2, 2), "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 2500,
}


def build(g, ctx):
    build_massif(g, ctx)
