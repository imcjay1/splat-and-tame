"""Storm stream, bend: the channel turns from -Z to +X; rotate in 90 degree steps. An 8-stud channel through slate
flagstones with a slate kerb, dark water and white foam over the rapids. Same footprint as T_Stream_Bend (16 x 4 x 16
studs, walkable top at 4)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_water import storm_stream  # noqa: E402

META = {
    "name": "St_Stream_Bend", "category": "tile", "tags": ["terrain", "water", "tileable"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"],
    "size": (32, 8, 32), "ground_y": 8, "closed": ["-z", "+x"], "preview_tile": None,
    "variants": {"A": {}, "B": {}}, "budget": 600,
}


def build(g, ctx):
    storm_stream(g, ctx, "NE")
