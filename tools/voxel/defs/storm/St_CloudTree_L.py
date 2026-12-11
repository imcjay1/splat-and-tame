"""Large cloud tree for Rod Fields: a thick twisted trunk, four sweeping limbs carrying clusters of small cloud puffs, wisps
trailing below. About 26 x 36 studs. Variants A, B. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudTree_L", "category": "foliage", "tags": ["tree", "storm", "decor", "solid-trunk"], "island": "storm",
    "islands": ["storm"], "size": (56, 88, 56), "budget": 5000,
    "variants": {"A": {"tones": ["wisp", "light", "wisp"]}, "B": {"tones": ["dark", "wisp", "dark"]}},
}


def build(g, ctx):
    cloud_tree2(g, 28, 28, ctx.params["tones"], 32, 5, 4, 14, 8, seed=ord(ctx.name[-1]) + 3)
