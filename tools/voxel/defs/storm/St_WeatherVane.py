"""Weather vane: a stone footing, a metal pole with N, E, S, W bars and a swinging vane on top. About 8 x 20 studs.
Variants A arrow, B cock, C lightning bolt. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_WeatherVane", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 44, 24), "budget": 1200,
    "variants": {"A": {"kind": "arrow"}, "B": {"kind": "cock"}, "C": {"kind": "bolt"}},
}


def build(g, ctx):
    k = ctx.params["kind"]
    plinth(g, 12, 12, 6, 6, 3, "rock", seed=1)
    g.box(9, 3, 9, 15, 6, 15, "stone")
    pole(g, 12, 12, 6, 34, w=2, rings=(16, 24), ring_role="gold")
    g.box(3, 26, 11, 21, 27, 13, "metal"); g.box(11, 26, 3, 13, 27, 21, "metal")
    for (x, z, ch) in ((12, 2, "n"), (12, 21, "s"), (2, 12, "w"), (21, 12, "e")):
        g.box(x - 1, 25, z - 1, x + 2, 28, z + 2, "metal.light")
    g.box(11, 34, 11, 13, 37, 13, "gold")
    if k == "arrow":
        g.box(4, 37, 11, 20, 39, 13, "accent")
        g.box(2, 36, 10, 5, 40, 14, "accent.light"); g.box(0, 37, 11, 2, 39, 13, "accent.light")
        g.box(19, 36, 9, 23, 40, 15, "accent.shade"); g.box(21, 38, 8, 24, 42, 16, "accent")
    elif k == "cock":
        g.box(6, 37, 10, 18, 41, 14, "gold"); g.box(4, 41, 10, 8, 46, 14, "gold"); g.box(2, 44, 11, 4, 46, 13, "gold.light")
        g.box(17, 41, 10, 21, 44, 14, "gold"); g.box(19, 44, 11, 22, 46, 13, "gold.light")
        g.box(8, 38, 8, 15, 40, 16, "gold.shade"); g.set(5, 45, 14, "ink")
    else:
        for i, (x, y, w_) in enumerate(((16, 43, 5), (13, 41, 6), (10, 39, 7), (12, 37, 5))):
            g.box(x - 2, y, 11, x - 2 + w_, y + 2, 13, "accent")
        g.box(5, 36, 11, 11, 38, 13, "accent.light")
    g.grass_cap("grass", depth=1, drip=0, under=("rock", "stone"))
