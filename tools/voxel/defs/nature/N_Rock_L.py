"""Rock L: A leaning three-slab stack with moss, B twin stones, C a shard with moss and a ledge. Chamfered slabs, sunlit top planes, a crack. Anchor = footprint bottom centre."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _rocks import *  # noqa

META = {
    "name": "N_Rock_L", "category": "rock", "tags": ["rock", "decor", "solid"], "island": "any",
    "islands": ["meadow", "meadow_d", "candy", "crystal", "storm"], "size": (24, 18, 24), "budget": 900, "tier": "S", "voxel": 0.5,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    rock(g, ctx.params["variant"])
