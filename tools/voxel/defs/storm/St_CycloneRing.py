"""Cyclone ring: a circular arena rim of leaning slate teeth with a swirl of cloud wisps and a glowing teal inner ring, for
Cyclone Ring. About 24 studs wide, ground-level inside. Variants A full ring, B broken ring, C with yellow teeth tips. Anchor =
bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CycloneRing", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (48, 22, 48), "budget": 3800,
    "variants": {"A": {"gap": 0, "tip": "stone.light"}, "B": {"gap": 4, "tip": "stone.light"}, "C": {"gap": 0, "tip": "accent"}},
}


def build(g, ctx):
    p = ctx.params; rng = ctx.rng
    g.chamfer_box(1, 0, 1, 47, 2, 47, "rock.shade", corner=14)
    for x in range(48):
        for z in range(48):
            d = np.hypot(x - 23.5, z - 23.5)
            if 18 <= d < 20.5:
                g.box(x, 2, z, x + 1, 3, z + 1, "glow") if False else None
            if 15.5 <= d < 17.5:
                g.box(x, 2, z, x + 1, 3, z + 1, "glow")
    n = 16
    for i in range(n):
        if p["gap"] and i % p["gap"] == 1:
            continue
        a = i * 6.283 / n
        x = int(23.5 + np.cos(a) * 20); z = int(23.5 + np.sin(a) * 20)
        h = 10 + int(rng.integers(0, 8))
        g.chamfer_box(x - 2, 2, z - 2, x + 3, h, z + 3, "rock", corner=1)
        g.chamfer_box(x - 1, h, z - 1, x + 2, h + 3, z + 2, p["tip"], corner=1)
        g.box(x, h - 5, z, x + 1, h - 1, z + 1, "glow")
    for i in range(3):
        a = i * 2.1
        puff(g, int(23.5 + np.cos(a) * 9), 8 + i * 3, int(23.5 + np.sin(a) * 9), 4, 2, 4, "mist", ry_down=1, q=1, cut=1)
