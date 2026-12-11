"""Large lightning rod: a three-legged iron tripod braced on a slate plate, a long ringed mast, a crown of prongs and a
glowing orb. About 14 x 40 studs. Variants A iron, B weathered wood legs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "St_LightningRod_L", "category": "prop", "tags": ["exempt-span", "storm", "landmark", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (28, 84, 28), "budget": 3000,
    "variants": {"A": {"leg": "metal"}, "B": {"leg": "wood"}},
}


def build(g, ctx):
    leg = ctx.params["leg"]
    plinth(g, 14, 14, 9.5, 9.5, 5, "rock", seed=1)
    for (sx, sz) in ((-1, -1), (1, -1), (0, 1)):
        for i in range(30):
            t = i / 29
            x = int(round(14 + sx * 9 * (1 - t))); z = int(round(14 + sz * 8 * (1 - t)))
            g.box(x - 1, 5 + i, z - 1, x + 2, 6 + i, z + 2, leg if i % 7 else leg + ".light")
    g.box(11, 20, 11, 17, 22, 17, "metal.light")
    pole(g, 14, 14, 5, 70, w=3, rings=(30, 42, 54), ring_role="gold")
    g.box(12, 70, 12, 16, 72, 16, "gold")
    for (dx, dz) in ((-4, 0), (4, 0), (0, -4), (0, 4)):
        g.box(14 + dx - 1, 66, 14 + dz - 1, 14 + dx + 1, 67, 14 + dz + 1, "metal")
        g.box(14 + dx - (1 if dx else 0), 67, 14 + dz - (1 if dz else 0), 14 + dx + (1 if dx else 0) + (1 if not dx else 0), 74, 14 + dz + (1 if dz else 0) + (1 if not dz else 0), "metal.light")
    g.box(13, 72, 13, 15, 78, 15, "gold.light")
    g.box(12, 78, 12, 16, 82, 16, "glow")
    g.box(13, 82, 13, 15, 84, 15, "trim")
    slate_skin(g, drip=1)
