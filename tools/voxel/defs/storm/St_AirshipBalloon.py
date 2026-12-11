"""Fallen balloon envelope: a deflated envelope in twelve alternating gore panels with dark seams, rope lines pinned over it
and a small wicker basket beside it, slumped over a rock. About 20 x 8 x 16 studs. Variants A yellow and white, B teal and white,
C slate with a glowing tear. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_AirshipBalloon", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (40, 20, 32), "budget": 3000,
    "variants": {"A": {"c": ("accent", "snow"), "tear": False}, "B": {"c": ("leaf", "snow"), "tear": False}, "C": {"c": ("rock", "stone"), "tear": True}},
}


def build(g, ctx):
    p = ctx.params
    m = np.zeros(g.shape, bool)
    m |= g.ellipsoid(20, 0, 16, 19, 9.5, 13, None, wobble=0.14, wobble_scale=5.0)
    m |= g.ellipsoid(7, 0, 22, 7, 6, 6, None, wobble=0.16, wobble_scale=3.0, seed=g.seed + 3)
    g.fill(m, p["c"][0])
    ang = np.arctan2(g.Z - 16.0, g.Y - 1.0)
    u = (ang + np.pi) / (2 * np.pi / 12)
    panel = np.floor(u).astype(int)
    g.paint(g.solid & (panel % 2 == 1), p["c"][1])
    g.paint(g.solid & ((u % 1.0) < 0.22), p["c"][0] + ".shade")
    g.paint(g.exposed_top() & (panel % 2 == 1), p["c"][1] + ".light")
    # rock the envelope sits on, and rope lines pinned over the panels
    g.chamfer_box(17, 0, 13, 24, 5, 19, "rock", corner=2)
    g.paint(g.exposed_top() & g.is_("rock"), "stone")
    for x in (9, 15, 26, 31):
        for z in range(4, 29):
            ys = np.where(g.solid[x, :, z])[0]
            if len(ys):
                g.set(x, int(ys.max()), z, "bark")
    # basket
    g.box(30, 0, 1, 37, 5, 7, "wood"); g.planks(g.is_("wood") & (g.X >= 30), ("wood", "wood.light", "wood.shade"), width=1, axis="x", seed=3)
    g.box(30, 5, 1, 37, 6, 7, "metal"); g.box(31, 5, 2, 36, 6, 6, "bark")
    for (x, z) in ((31, 3), (36, 3)):
        for j in range(8):
            g.set(x - j // 3, 6 + j, z + j // 2 + 1 if False else z, "bark")
    if p["tear"]:
        g.box(24, 8, 3, 28, 11, 5, "glow")
