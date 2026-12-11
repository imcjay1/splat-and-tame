"""Island-shell mass, 64 x 64 studs on the 1-stud tier, 48 high: rolling base hills with rotated, eroded mesa masses, stepped skirts and stone outcrops. JOIN RULES: height on every border is exactly 16 (A, B) or 28 (C, D), so masses of the same class meet flush; mixing classes leaves a cliff step to cover with T_Cliff_*_H8/H16/H24/H32 along the join. Sides open."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_mass, PAL4

META = {
    "name": "T_Massif_Mass_64", "category": "cliff", "tags": ["terrain", "massif", "solid"],
    "island": "any", "palettes": PAL4, "voxel": 1.0,
    "size": (64, 48, 64), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 4000,
    "preview_tile": (2, 2),
}


def build(g, ctx):
    build_mass(g, ctx, 64)
