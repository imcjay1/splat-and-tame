"""Giant arching roots for Puff Tree Roots (A grand arch with a small arch, B interlocked hoops, C tall arch with a root-stack leg and tendrils). T tier, bark as L_GreatPuffTree."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _v3 import *  # noqa

META = {
    "name": "N_Root_Arch", "category": "foliage", "tags": ["decor", "solid"], "island": "any",
    "islands": ["meadow_a", "meadow_e", "meadow", "meadow_d", "candy"], "size": (48, 28, 24), "budget": 6000, "tier": "T", "voxel": 1.0,
    "max_col_boxes": 24,
    "variants": {"A": {}, "B": {}, "C": {}},
}


def build(g, ctx):
    root_arch(g, ctx.params["variant"])
