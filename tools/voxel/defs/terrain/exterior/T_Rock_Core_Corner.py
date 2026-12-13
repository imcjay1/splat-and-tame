"""Core mass, 128 x 128, Corner: one cell of the island-wide inverted dome (canonical cell Corner of the south-east quadrant; the composer turns it into place). Lumps, strata ledges, stalactites."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Core_Corner", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (128, 176, 128), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 5000,
    "texture": "unique", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_core(g, ctx, "Corner")
