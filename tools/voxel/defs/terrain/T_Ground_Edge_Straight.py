"""Island rim tile (straight): 16 x 16 studs, 14 high, walkable top at 14 studs, flush grass lip with sheets of grass dripping
down the face, then a stepped taper (one rock course per stratum) that ends exactly 8 studs back, so an underside chunk
whose outer wall sits 8 studs inside the lip continues it. Face is -Z. Variants D, E and F bite the lip back 1 to 6 studs in places (the skyline variation of the spec), matching the other straights at both ends. Rotate in 90 degree steps; the corners join
the straights with identical profiles at the seam."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_rim

META = {
    "name": "T_Ground_Edge_Straight", "category": "cliff", "tags": ["terrain", "rim", "walkable", "solid"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 28, 32), "ground_y": 28, "closed": ["+x", "-x", "+z"],
    "preview_tile": (3, 1),
    "variants": {"A": {}, "B": {}, "C": {}, "D": {}, "E": {}, "F": {}}, "budget": 900,
}


def build(g, ctx):
    build_rim(g, ctx, "straight", META["closed"])
