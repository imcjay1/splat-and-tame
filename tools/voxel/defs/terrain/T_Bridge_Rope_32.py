"""Natural rope and plank walkway: 32 studs long, 6 wide, deck 9 studs up at the ends sagging 2 studs at mid-span, bark end posts, rope stringers and hand ropes. Variant B has missing planks and moss. For crossings between cells (structures has the wooden bridges)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_rope_bridge, PAL4

META = {
    "name": "T_Bridge_Rope_32", "category": "bridge", "tags": ["terrain", "bridge", "walkable", "rope"],
    "island": "any", "palettes": PAL4, "voxel": 0.5,
    "size": (64, 26, 12), "ground_y": 18, "closed": [],
    "variants": {"A": {}, "B": {}}, "budget": 1500,
}


def build(g, ctx):
    build_rope_bridge(g, ctx)
