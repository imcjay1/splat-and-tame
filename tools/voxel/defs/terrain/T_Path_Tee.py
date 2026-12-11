"""Path overlay (Tee): 16 x 16 studs, 0.5 stud thick, an 8-stud-wide cobbled path that joins -Z, +Z and +X (stem to +X). Lay it on a
T_Ground_Flat_D (the relief-free ground variant) at the ground surface; it sits half a stud proud. Edges wobble inside the
tile and are exact at tile borders, so pieces join. A is hand-laid cobbles with a worn edge, B flagstones with edge stones.
Arms: N = -Z, E = +X, S = +Z, W = -X; rotate in 90 degree steps."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import build_path

META = {
    "name": "T_Path_Tee", "category": "path", "tags": ["terrain", "path", "overlay"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "size": (32, 1, 32), "ground_y": 1, "closed": ["-z", "+z", "+x", "-y"],
    "preview_tile": None, "variants": {"A": {}, "B": {}}, "budget": 400,
}


def build(g, ctx):
    build_path(g, ctx, "NSE")
