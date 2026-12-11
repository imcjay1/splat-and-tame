"""Medium floating rock islet, 24 x 24 studs by 26 high: grass-capped, stepped inverted cone with strata and a hanging
point. A to D vary taper, squash and lean. Decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_skyrock

META = {
    "name": "K_SkyRock_M", "category": "rock", "tags": ["sky", "skyrock", "decor"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (48, 52, 48), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 1500,
}


def build(g, ctx):
    build_skyrock(g, ctx, 11.6, 26)
