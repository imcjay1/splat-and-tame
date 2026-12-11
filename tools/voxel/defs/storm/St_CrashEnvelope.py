"""Crash-site envelope (multi-piece set): a vast collapsed balloon envelope in alternating gore panels with dark seams, torn
open at one end with a single glowing tear (one Neon part), ropes pinned over it and a stove-in basket. About 40 x 14 x 28
studs. Variants A yellow and white, B teal and white, C slate. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CrashEnvelope", "category": "prop", "tags": ["prop", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (80, 30, 56), "budget": 5600,
    "variants": {"A": {"c": ("accent", "cloud")}, "B": {"c": ("leaf", "cloud")}, "C": {"c": ("rock", "stone")}},
}


def build(g, ctx):
    c = ctx.params["c"]
    m = np.zeros(g.shape, bool)
    m |= g.ellipsoid(36, 0, 30, 34, 15, 24, None, wobble=0.18, wobble_scale=6.0)
    m |= g.ellipsoid(62, 0, 20, 14, 9, 12, None, wobble=0.2, wobble_scale=4.0, seed=g.seed + 3)
    m &= ~((g.X > 66) & (g.Z > 10) & (g.Z < 22) & (g.Y > 4))          # torn mouth
    g.fill(m, c[0])
    ang = np.arctan2(g.Z - 30.0, g.Y - 1.0)
    u = (ang + np.pi) / (2 * np.pi / 14)
    panel = np.floor(u).astype(int)
    g.paint(g.solid & (panel % 2 == 1), c[1])
    g.paint(g.solid & ((u % 1.0) < 0.2), c[0] + ".shade")
    g.paint(g.exposed_top() & (panel % 2 == 1), c[1] + ".light")
    for x in (12, 22, 32, 44, 54):
        for z in range(6, 52):
            ys = np.where(g.solid[x, :, z])[0]
            if len(ys):
                g.set(x, int(ys.max()), z, "bark")
    g.chamfer_box(30, 0, 24, 40, 6, 32, "rock", corner=2)
    g.box(4, 0, 4, 14, 6, 14, "wood"); g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=1, axis="x", seed=3)
    g.box(4, 6, 4, 14, 7, 14, "metal"); g.box(6, 6, 6, 12, 7, 12, None)
    g.box(36, 12, 4, 41, 16, 6, "glow")
