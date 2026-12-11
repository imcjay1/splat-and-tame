"""Large cloud-wisp tree for Nimbus Terraces: a thick bent trunk and a crown of five puffs with trailing wisps.
About 21 x 35 studs. Variants A white wisp, B dark storm wisp. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudTree_L", "category": "foliage", "tags": ["tree", "storm", "decor", "solid-trunk"], "island": "storm",
    "islands": ["storm"], "size": (42, 72, 42), "budget": 4000,
    "variants": {"A": {"tones": ["wisp", "wisp", "light"]}, "B": {"tones": ["dark", "wisp", "dark"]}},
}


def build(g, ctx):
    cloud_tree(g, 21, 21, ctx.params["tones"], 28, 48, 15, 9, tw=6, seed=3)
