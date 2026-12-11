"""Crystal flower: a slim stone stalk, two leaf shards and a lotus of petal shards round a glowing heart.
About 8 x 11 x 8 studs. Variants A lilac bloom, B ice bloom, C three blooms at different heights. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CrystalFlower", "category": "prop", "tags": ["crystal", "decor"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (16, 22, 16), "budget": 1000,
    "variants": {"A": {"roles": ["leaf_alt"], "n": 1}, "B": {"roles": ["leaf"], "n": 1}, "C": {"roles": ["leaf_alt", "leaf"], "n": 3}},
}


def bloom(g, cx, cz, y, role, h=7, ring=2):
    for i in range(6):
        a = 6.2832 * i / 6 + 0.3
        c, s = np.cos(a), np.sin(a)
        shard(g, cx + int(round(c * ring)), cz + int(round(s * ring)), y, 3, h - (i % 2), lean=(c * 2.5, s * 2.5), role=role,
              q=1, lit=False, tip="trim")
    g.box(cx - 1, y, cz - 1, cx + 1, y + 4, cz + 1, "glow")


def build(g, ctx):
    r = ctx.params["roles"]
    g.box(5, 0, 5, 11, 1, 11, "rock")
    g.box(6, 1, 6, 10, 2, 10, "rock.light")
    if ctx.params["n"] == 1:
        g.box(7, 1, 7, 9, 10, 9, "stone")
        g.box(9, 3, 7, 12, 4, 9, "leaf.shade"); g.box(11, 4, 7, 13, 5, 9, "leaf.shade"); g.box(12, 5, 7, 14, 6, 9, "leaf.light")
        g.box(4, 5, 7, 7, 6, 9, "leaf.shade"); g.box(3, 6, 7, 5, 7, 9, "leaf.shade"); g.box(2, 7, 7, 4, 8, 9, "leaf.light")
        bloom(g, 8, 8, 10, r[0])
    else:
        for (x, z, hh, ro, rr) in ((8, 8, 11, r[0], 2), (3, 11, 5, r[1], 1), (13, 4, 6, r[1], 1)):
            g.box(x - 1, 1, z - 1, x + 1, hh, z + 1, "stone")
            bloom(g, x, z, hh, ro, h=7 if hh > 8 else 5, ring=rr + 1)
    g.paint(g.is_("stone"), "stone.shade")
