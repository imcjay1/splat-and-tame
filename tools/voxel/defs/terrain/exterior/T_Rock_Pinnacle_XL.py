"""Hero pinnacle XL: a leaning spike 140 long with strata ledges, spurs and broken twin tips; the flat top tucks into the core above."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Pinnacle_XL", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating", "hero"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (56, 140, 56), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 6900,
    "texture": "shared", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_pinnacle(g, ctx, "XL")
