"""Cloud bridge: a 32 stud walkable span of fat cloud puffs with a dark underside, wisp rails along both edges, tapered
end landings and a few trailing strands. Walkable top at 4.5 studs. Variants A white, B storm grey, C teal-tinted. Runs along
X; both ends sit at the same height so spans chain. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CloudBridge_32", "category": "path", "tags": ["path", "walkable", "cloud", "storm"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 22, 24), "budget": 3500, "ground_y": 10,
    "variants": {"A": {"tone": "light", "rail": "wisp"}, "B": {"tone": "dark", "rail": "mist"}, "C": {"tone": "wisp", "rail": "light"}},
}


def build(g, ctx):
    p = ctx.params; rng = ctx.rng
    cz = 12
    for x in range(5, 60, 6):
        puff(g, x, 6, cz, 5, 4, 9, p["tone"], ry_down=4, q=1, cut=1, flat_top=True)
    puff(g, 32, 3, cz, 30, 3, 9, "dark", ry_down=2, q=1, cut=2)
    for sz in (cz - 9, cz + 9):
        for x in range(4, 60, 7):
            puff(g, x + int(rng.integers(-1, 2)), 12, sz, 3, 3, 3, p["rail"], ry_down=2, q=1, cut=1)
    for i in range(10):
        x = int(rng.integers(6, 58)); z = cz + int(rng.integers(-8, 9))
        ln = int(rng.integers(3, 7))
        for j in range(ln):
            g.set(x, 4 - j, z, "leaf.light" if j < ln - 1 else "leaf_alt")
