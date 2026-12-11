"""Small wind turbine: a slim tower, nacelle and a three-blade rotor, scattered between the giants. About 12 x 22 x 8 studs.
Variants A white, B yellow banded, C slate with teal blades. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_TurbineSmall", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (28, 46, 18), "budget": 2000,
    "variants": {"A": {"t": ("snow", "trim"), "b": "snow", "tip": "accent"}, "B": {"t": ("accent", "trim"), "b": "trim", "tip": "accent"}, "C": {"t": ("stone", "rock"), "b": "trim", "tip": "leaf_alt"}},
}


def build(g, ctx):
    p = ctx.params
    cx, cz = 14, 9
    plinth(g, cx, cz, 5, 5, 2, "rock", seed=1)
    for y in range(2, 30):
        hw = int(round(3 - 1.0 * (y - 2) / 28))
        g.chamfer_box(cx - hw, y, cz - hw, cx + hw, y + 1, cz + hw, p["t"][(y // 6) % 2], corner=1)
    g.chamfer_box(cx - 2, 30, cz - 3, cx + 2, 34, cz + 4, "trim", corner=1)
    g.box(cx - 1, 31, cz - 5, cx + 1, 33, cz - 3, "gold")
    for k in range(3):
        blade(g, cx, 32, cz - 4, 1.5708 + k * 2.0944, 13, 3, 2, p["b"], p["tip"])
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
