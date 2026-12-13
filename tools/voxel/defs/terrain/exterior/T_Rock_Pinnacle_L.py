"""Hero pinnacle L: a leaning spike 100 long with strata ledges, spurs and broken twin tips; the flat top tucks into the core above."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Pinnacle_L", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating", "hero"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (40, 100, 40), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 4000,
    "texture": "unique", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_pinnacle(g, ctx, "L")
