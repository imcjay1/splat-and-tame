"""M_SpawnPad: the spawn pad, 8 x 8 studs: a paint splat whose gold ring ripples out into its droplets. Flat enough to walk
on (top of the splat 0.5 stud, as before). Parts: Body, Ring, Drop (six)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _mk import *  # noqa: E402,F401,F403

META = meta("M_SpawnPad", (32, 4, 32), ["Body", "Ring", "Drop"], budget=900, voxel=0.25)
MACHINE = {
    "kind": "SpawnPad", "radius": 50, "cost": 1,
    "parts": [{"n": "Body"}, {"n": "Ring", "j": (16, 1, 16)}]
             + [{"n": "Drop", "i": k + 1, "j": (16 - 14.4 * float(np.sin(np.radians(a))), 0, 16 - 14.4 * float(np.cos(np.radians(a)))), "at": [0, 0, 0, a]}
                for k, a in enumerate((20, 85, 140, 205, 265, 320))],
    "spots": {"top": (16, 2, 16)},
}


def build(g, ctx):
    v = ctx.params["variant"]
    if v == "Body":
        splat(g, "y", 16, 16, 12.6, 0, 1, "accent.shade", seed=0.4, lobes=8)
        splat(g, "y", 16, 16, 12.0, 1, 2, "accent", seed=0.4, lobes=8)
        g.fill(disc2(g, 16, 16, 7.2, 1, 2), "trim")
        g.fill(disc2(g, 16, 16, 7.2, 0, 1), "accent.shade")
        bitmapy(g, PAW2, 11, 11, 1, 2, "accent")
        g.box(8, 1, 20, 10, 2, 22, "accent.light")
        g.box(21, 1, 8, 24, 2, 10, "accent.light")
    elif v == "Ring":
        g.fill(disc2(g, 16, 16, 9.4, 1, 2, inner=8.0), "gold")
        a = ((np.arctan2(g.Z + 0.5 - 16, g.X + 0.5 - 16) + np.pi) / (np.pi / 4)).astype(int)
        g.paint(a % 2 == 0, "gold.light")
    else:
        g.box(15, 0, 0, 18, 1, 3, "accent")
        g.box(15, 1, 0, 17, 2, 2, "accent.light")
