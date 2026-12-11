"""Marsh reeds: a clump of tall teal reeds with fat yellow-brown seed heads and a few glowing bulbs, for the Static Marsh.
About 8 x 8 x 10 studs. Variants A tight, B wide, C with glow bulbs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_MarshReeds", "category": "foliage", "tags": ["foliage", "storm", "decor"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (16, 22, 16), "budget": 900,
    "variants": {"A": {"n": 7, "r": 4}, "B": {"n": 10, "r": 6}, "C": {"n": 8, "r": 5}},
}


def build(g, ctx):
    p = ctx.params; rng = ctx.rng
    g.chamfer_box(1, 0, 1, 15, 2, 15, "grass.shade", corner=3)
    for i in range(p["n"]):
        a = i * 2.4 + rng.random()
        cx = 8 + int(round(np.cos(a) * rng.random() * p["r"])); cz = 8 + int(round(np.sin(a) * rng.random() * p["r"]))
        cx = max(1, min(14, cx)); cz = max(1, min(14, cz))
        h = int(rng.integers(10, 20))
        g.box(cx, 2, cz, cx + 1, h, cz + 1, "leaf" if i % 2 else "leaf.shade")
        if i % 3 == 0:
            g.box(cx, h - 4, cz, cx + 2, h, cz + 2, "wood"); g.box(cx, h, cz, cx + 1, h + 2, cz + 1, "wood.light")
    if ctx.name.endswith("_C"):
        for (x, z, h) in ((4, 5, 16), (11, 10, 18)):
            g.box(x, 2, z, x + 1, h, z + 1, "leaf"); g.box(x - 1, h, z - 1, x + 2, h + 3, z + 2, "glow")
