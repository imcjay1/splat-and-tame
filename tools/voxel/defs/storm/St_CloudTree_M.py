"""Cloud-wisp tree: a bent bark trunk carrying a crown of wisp-cloud puffs, teal on the underside, with trailing wisps.
About 13 x 22 studs. Variants A white wisp, B dark storm wisp, C mixed. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudTree_M", "category": "foliage", "tags": ["tree", "storm", "decor", "solid-trunk"], "island": "storm",
    "islands": ["storm"], "size": (26, 44, 26), "budget": 2500,
    "variants": {"A": {"tones": ["wisp", "wisp", "wisp"]}, "B": {"tones": ["dark", "dark", "dark"]}, "C": {"tones": ["wisp", "dark", "light"]}},
}


def build(g, ctx):
    cloud_tree(g, 13, 13, ctx.params["tones"], 17, 28, 9, 6)
