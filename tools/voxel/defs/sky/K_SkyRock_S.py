"""Small floating rock islet, 12 x 12 studs by 14 high: grass cap with drips over a stepped inverted cone and a hanging
point. A to D vary taper, squash and lean. Decor, no collision."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import build_skyrock

META = {
    "name": "K_SkyRock_S", "category": "rock", "tags": ["sky", "skyrock", "decor"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (24, 28, 24), "ground_y": None, "closed": [],
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}}, "budget": 600,
}


def build(g, ctx):
    build_skyrock(g, ctx, 5.8, 14)
