"""Rim headland, 96 wide, for an H32 rim (world/hub5b; shapes in _silhouette.py): the hub's big lobes, a rounded rock nose jutting up to 36 studs out of the face plane, its turf shelf 2 under the lawn, sweeping back in below the cliff foot. Face plane 36 behind the front, rock 12 back."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X
import _silhouette as S

META = {
    "name": "T_Rock_Headland_96_H32", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "floating"], "island": "any",
    "palettes": X.PAL4 + ["hub"], "voxel": 1.0, "size": (96, 56, 48),
    "variants": {"A": {"cliff": 32, "jut": 34, "shelf": 2}, "B": {"cliff": 32, "jut": 30, "shelf": 2}},
    "budget": 4200, "texture": "shared", "collision": "none",
}


def build(g, ctx):
    S.build_jut(g, ctx, "head")
