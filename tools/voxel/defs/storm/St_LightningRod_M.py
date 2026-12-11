"""Lightning rod: a rock footing, a ringed metal pole with a gold spike and a Neon tip, scorch marks at the foot.
About 8 x 26 studs. Variants A plain with a yellow pennant, B with four side prongs, C leaning and scorched with a bolt crack.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_LightningRod_M", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (16, 56, 16), "budget": 1500,
    "variants": {"A": {"kind": "pennant"}, "B": {"kind": "prongs"}, "C": {"kind": "scorch"}},
}


def build(g, ctx):
    k = ctx.params["kind"]
    plinth(g, 8, 8, 5.5, 5.5, 4, "rock", seed=1)
    g.chamfer_box(5, 4, 5, 11, 6, 11, "stone", corner=1)
    pole(g, 8, 8, 6, 46, w=2, rings=(14, 24, 34))
    g.box(7, 46, 7, 9, 50, 9, "gold")
    g.box(7, 50, 7, 9, 53, 9, "gold.light")
    g.box(7, 53, 7, 9, 54, 9, "glow")
    if k == "pennant":
        g.box(9, 40, 8, 16, 44, 9, "accent")
        g.box(12, 41, 8, 16, 43, 9, "accent.light")
    if k == "prongs":
        for (dx, dz) in ((-4, 0), (4, 0), (0, -4), (0, 4)):
            g.box(8 + dx - (1 if dx else 0), 40, 8 + dz - (1 if dz else 0), 8 + dx + 1, 41, 8 + dz + 1, "metal")
            g.box(8 + dx, 41, 8 + dz, 8 + dx + 1, 46, 8 + dz + 1, "metal.light")
    if k == "scorch":
        bolt(g, 13, 12, 3, 10, seed=2)
        g.box(1, 4, 5, 3, 7, 9, "rock.shade")
    slate_skin(g, drip=1)
    g.paint(g.is_any("stone") & (g.Y < 6), "stone")
