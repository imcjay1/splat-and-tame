"""Ice plates: a 16-stud tile of broken ice plates at slightly different heights with dark cracks between them.
Variants A lilac, B ice blue, C mixed with glow-lit cracks. Walkable; surface at 2 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_IcePlate", "category": "tile", "tags": ["ground", "walkable", "crystal"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 6, 32), "ground_y": 4, "budget": 1200,
    "variants": {"A": {"roles": ["leaf_alt"], "glow": False}, "B": {"roles": ["leaf"], "glow": False}, "C": {"roles": ["leaf", "leaf_alt"], "glow": True}},
}


def build(g, ctx):
    W, H, D = g.shape
    rng = ctx.rng
    seeds = [(rng.uniform(0, 16), rng.uniform(0, 16)) for _ in range(7)]
    cell = 2
    n = W // cell
    ids = np.zeros((n, n), int)
    gap = np.zeros((n, n), bool)
    for i in range(n):
        for j in range(n):
            d = sorted((np.hypot(i - sx, j - sz), k) for k, (sx, sz) in enumerate(seeds))
            ids[i, j] = d[0][1]
            gap[i, j] = (d[1][0] - d[0][0]) < 0.9
    roles = ctx.params["roles"]
    for i in range(n):
        for j in range(n):
            x, z = i * cell, j * cell
            k = ids[i, j]
            if gap[i, j]:
                g.box(x, 0, z, x + cell, 2, z + cell, "leaf.shade" if roles[0] == "leaf" else "wood")
                if ctx.params["glow"] and (i + j) % 3 == 0:
                    g.box(x, 2, z, x + 1, 3, z + 1, "glow")
            else:
                top = 3 + (k % 2)
                r = roles[k % len(roles)]
                lt, md, sh = ramp(r)
                g.box(x, 0, z, x + cell, top, z + cell, md if k % 3 else lt)
                g.box(x, top - 1, z, x + cell, top, z + cell, lt if k % 3 else "grass")
    g.paint(g.solid & (g.Y == 0), "stone.shade")
    g.speckle(g.exposed_top(), "grass.light", 0.12, seed=3)
