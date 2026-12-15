"""Terrace end cap (pass 7, holes7): two studs of a terrace bank's end profile, so a terrace edge run that stops in the
open (no corner, no next edge) is closed instead of showing the hole into the bank.

T_Terrace_Edge_Straight, T_Terrace8_Edge_Straight and T_Terrace12_Edge_Straight have both ends closed (the next edge
or a corner carries on); compose/seal.py puts one of these against every open end it finds, in the terrace's own frame
(same yaw, front -Z at the foot), centred one stud past the end. The profile is the canonical one every terrace end
carries (terrace_solid natural=False), painted like the bank: turf on the steps, soil, stone, rock. Shared atlas
texture. Variants: H4, H8, H12 (the rise)."""
import os, sys

import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_terrain import canonical_faces, strata_from_top  # noqa: E402
from _helpers_v3 import terrace_solid  # noqa: E402

RISE = {"H4": 4, "H8": 8, "H12": 12}


def _size(params, tile):
    h = RISE[params.get("variant", "H8")]
    return (2, h, h)


META = {
    "name": "T_Seal_Terrace", "category": "trim", "tags": ["terrain", "terrace", "seal"],
    "island": "any", "palettes": ["meadow", "candy", "crystal", "storm"],
    "voxel": 1.0, "size": _size, "texture": "shared", "collision": "none",
    "variants": {k: {} for k in RISE}, "budget": 200,
}


def build(g, ctx):
    W, H, D = g.shape
    if H == 4:  # T_Terrace_Edge_Straight is a 4-high cliff course (build_cliff), not a terrace bank
        P = np.asarray(canonical_faces(H))
        t = H - 1 - np.arange(H)
        s = np.broadcast_to(np.arange(D)[None, None, :] >= P[t][None, :, None], (W, H, D))
    else:
        s = terrace_solid("straight", H, "A", W, D, natural=False)
    g.fill(s, "rock")
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
    strata_from_top(g, H, [(2, "soil"), (H // 2 + 1, "stone"), (10 ** 4, "rock")], seed=ctx.seed, dither=0.0)
