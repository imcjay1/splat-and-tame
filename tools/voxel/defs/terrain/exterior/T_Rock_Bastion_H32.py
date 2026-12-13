"""Rim corner bastion for an H32 rim (world/silhouette3; shapes in _silhouette.py): an add-on over a convex island corner's CornerOut, a rounded rock mass (radius 40 round a centre 14 inside the corner) that juts up to 26 out of both faces and 20 past the square corner, turf shelf under the corner lip, shrinking back to the faces down the taper. Island corner point at (28, 28) in the 84 x 84 box."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _exterior as X
import _silhouette as S

META = {
    "name": "T_Rock_Bastion_H32", "category": "cliff", "tags": ["terrain", "cliff", "exterior", "corner", "floating"], "island": "any",
    "palettes": X.PAL4, "voxel": 1.0, "size": (84, 52, 84),
    "variants": {"A": {"cliff": 32, "corner": 28, "centre": 14, "radius": 40}, "B": {"cliff": 32, "corner": 28, "centre": 14, "radius": 40}, "C": {"cliff": 32, "corner": 28, "centre": 14, "radius": 40, "shelf": 2}},
    "budget": 5200, "texture": "shared", "collision": "none",
}


def build(g, ctx):
    S.build_bastion(g, ctx)
