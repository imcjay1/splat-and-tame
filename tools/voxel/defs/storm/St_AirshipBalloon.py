"""Fallen balloon envelope: a deflated, lumpy yellow and white striped envelope slumped over a rock with rope lines and a
torn patch. About 20 x 8 x 16 studs. Variants A yellow and white, B teal and white, C dark with a glowing tear.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_AirshipBalloon", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm"], "size": (40, 18, 32), "budget": 2500,
    "variants": {"A": {"c": ("accent", "snow"), "tear": False}, "B": {"c": ("leaf", "snow"), "tear": False}, "C": {"c": ("rock", "stone"), "tear": True}},
}


def build(g, ctx):
    p = ctx.params
    m = np.zeros(g.shape, bool)
    m |= g.ellipsoid(20, 0, 16, 19, 8.5, 14, None, wobble=0.18, wobble_scale=5.0)
    m |= g.ellipsoid(8, 0, 22, 8, 6, 7, None, wobble=0.2, wobble_scale=3.0, seed=g.seed + 3)
    g.fill(m, p["c"][0])
    stripe = ((g.X + g.Z // 2) // 4) % 2 == 0
    g.paint(g.solid & stripe, p["c"][1])
    g.paint(g.exposed_top(), p["c"][0] if True else None)
    g.paint(g.exposed_top() & stripe, p["c"][1] + ".light")
    g.speckle(g.solid, p["c"][0] + ".shade", 0.08, seed=2)
    g.box(18, 0, 14, 22, 5, 18, "rock"); g.box(19, 5, 15, 21, 6, 17, "rock.shade")
    for x in (6, 14, 26, 34):
        g.box(x, 0, 3, x + 1, 2, 30, "bark") if False else None
    for (x, z) in ((6, 4), (30, 5), (35, 22), (4, 27)):
        g.box(x, 0, z, x + 1, 3, z + 9 if z < 15 else z - 9 if False else z + 1, "bark")
    if p["tear"]:
        g.box(24, 6, 3, 28, 9, 5, "glow")
        g.box(23, 7, 2, 24, 9, 3, "ink")
