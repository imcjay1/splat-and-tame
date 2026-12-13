"""Major hanging mass L (112 wide, 140 deep): a bulging hanging mountain tapering to a point or two, with sub-lobes, overhanging strata, a hollow and stalactites; the flat top tucks into the core (XL: the hub's centre)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_Mass_L", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating", "hero"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (112, 140, 112), "variants": {"A": {}, "B": {}, "C": {}}, "budget": 6200,
    "texture": "unique", "collision": "none",
    "closed": ["+y"],
}


def build(g, ctx):
    X.build_mass(g, ctx, "L")
