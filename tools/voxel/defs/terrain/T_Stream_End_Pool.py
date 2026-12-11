"""Stream end into a pool: a pool-edge tile (bank on -Z) with the 8-stud stream channel of T_Stream_Straight cut through the bank. The stream arrives from -Z; the pool continues along X into T_Water_Pool_Edge or Corner. Water is a Glass part."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_v3 import build_stream_end_pool, PAL4

META = {
    "name": "T_Stream_End_Pool", "category": "tile", "tags": ["terrain", "water", "tileable"],
    "island": "any", "palettes": PAL4, "voxel": 0.5,
    "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "-x"],
    "variants": {"A": {}, "B": {}}, "budget": 900,
    "preview_tile": (3, 1),
}


def build(g, ctx):
    build_stream_end_pool(g, ctx)
