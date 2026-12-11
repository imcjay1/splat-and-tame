"""Cloud tree: a twisted two-tone trunk, bark limbs sweeping up, each tipped with a cluster of small irregular cloud puffs
and wisps trailing below. About 13 x 22 studs. Variants A wisp-teal, B storm dark, C mixed. Anchor = trunk base centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudTree_M", "category": "foliage", "tags": ["tree", "storm", "decor", "solid-trunk"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (32, 52, 32), "budget": 3000,
    "variants": {"A": {"tones": ["wisp", "light", "wisp"]}, "B": {"tones": ["dark", "wisp", "dark"]}, "C": {"tones": ["light", "dark", "wisp"]}},
}


def build(g, ctx):
    cloud_tree2(g, 16, 16, ctx.params["tones"], 18, 3, 3, 8, 5, seed=ord(ctx.name[-1]))
