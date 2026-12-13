"""Rim buttress, 32 wide, replaces a 32-wide H48 rim cliff (world/silhouette3; shapes in _silhouette.py): a narrow rock rib jutting about 20 studs out of the face plane, its top under the cliff top, tapering below the cliff foot. Face plane 20 behind the front, rock 12 back."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X
import _silhouette as S

META = {
    "name": "T_Rock_Buttress_32_H48", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "floating"], "island": "any",
    "palettes": X.PAL4, "voxel": 1.0, "size": (32, 72, 32),
    "variants": {"A": {"cliff": 48, "jut": 20}, "B": {"cliff": 48, "jut": 16}},
    "budget": 2600, "texture": "shared", "collision": "none",
}


def build(g, ctx):
    S.build_jut(g, ctx, "rib")
