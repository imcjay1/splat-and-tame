"""Rock S: A leaning three-slab stack with moss, B twin stones, C a shard with moss and a ledge. Chamfered slabs, sunlit top planes, a crack. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _rocks import *  # noqa

META = {
    "name": "N_Rock_S", "category": "rock", "tags": ["rock", "decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (16, 12, 16), "budget": 450, "tier": "F", "voxel": 0.25,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    rock(g, ctx.params["variant"])
