"""Rim headland, 64 wide, replaces a 64-wide H32 rim cliff (world/silhouette3; shapes in _silhouette.py): a rounded rock nose jutting up to 24 studs out of the face plane, its top a turf shelf under the cliff top, sweeping back in below the cliff foot. Face plane 24 behind the front, rock 12 back."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X
import _silhouette as S

META = {
    "name": "T_Rock_Headland_64_H32", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "floating"], "island": "any",
    "palettes": X.PAL4, "voxel": 1.0, "size": (64, 52, 36),
    "variants": {"A": {"cliff": 32, "jut": 24}, "B": {"cliff": 32, "jut": 20}, "C": {"cliff": 32, "jut": 26}, "D": {"cliff": 32, "jut": 24, "shelf": 2}},
    "budget": 4200, "texture": "shared", "collision": "none",
}


def build(g, ctx):
    S.build_jut(g, ctx, "head")
