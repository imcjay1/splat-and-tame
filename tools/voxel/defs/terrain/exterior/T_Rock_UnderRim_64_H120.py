"""Under-rim lobe, 64 wide, 120 deep: hangs from a rim cliff's bottom, its face 2 studs behind the cliff plane, curving in under the island to full depth 64 studs in; strata ledges and stalactites."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X

META = {
    "name": "T_Rock_UnderRim_64_H120", "category": "cliff", "tags": ["terrain", "underside", "exterior", "floating"], "island": "any", "palettes": X.PAL4,
    "voxel": 1.0, "size": (64, 120, 72), "variants": {"A": {}, "B": {}, "C": {}, "F6": {"shape": "A", "lvl": (6, 6)}, "F12": {"shape": "B", "lvl": (12, 12)}, "U0": {"shape": "C", "lvl": (0, 6)}, "U6": {"shape": "A", "lvl": (6, 12)}, "D6": {"shape": "B", "lvl": (6, 0)}, "D12": {"shape": "C", "lvl": (12, 6)}}, "budget": 4600,
    "texture": "shared", "collision": "none",
}


def build(g, ctx):
    X.build_under_rim(g, ctx, "straight")
