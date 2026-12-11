"""Frozen waterfall: a ridged curtain of ice columns hanging from a frosted cliff lip down to a heaped ice pool at its
foot. Variants A ice, B lilac-veined, C half frozen with a thin Glass trickle. About 8 x 7 x 34 studs. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_FrozenFall", "category": "cliff", "tags": ["crystal", "cliff", "waterfall", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (16, 68, 16), "budget": 2500,
    "variants": {"A": {"vein": None, "trickle": False}, "B": {"vein": "leaf_alt", "trickle": False}, "C": {"vein": None, "trickle": True}},
}


def build(g, ctx):
    p = ctx.params
    rng = ctx.rng
    g.box(0, 0, 9, 16, 62, 16, "rock")
    g.box(1, 62, 8, 15, 66, 16, "rock")
    g.strata([(3, "rock.shade"), (20, "rock"), (40, "rock"), (99, "stone")], wobble=1, scale=4, under=("rock",))
    g.box(0, 62, 6, 16, 66, 10, "stone")  # lip overhanging the fall
    # ice curtain: 2-wide columns that hang from the lip to the pool, bulging every so often
    for i, x in enumerate(range(1, 15, 2)):
        wd = 2
        low = 5 + int(rng.integers(0, 6))
        for y in range(low, 63):
            bulge = 1 if ((y + i * 5) % 14) < 3 else 0
            r = "leaf.light" if (y + i) % 9 < 3 else ("leaf" if (i % 2) else "grass")
            if p["vein"] and i % 3 == 1:
                r = p["vein"]
            g.box(x - bulge, y, 6 - bulge, x + wd, y + 1, 9, r)
    if p["trickle"]:
        g.box(7, 4, 5, 9, 63, 6, None)
        g.box(7, 8, 6, 9, 62, 8, "water")
    # pool of heaped ice at the foot
    g.chamfer_box(0, 0, 0, 16, 3, 12, "leaf.light", corner=3)
    g.chamfer_box(2, 3, 2, 14, 5, 10, "grass", corner=2)
    for x, z in ((3, 2), (10, 1), (13, 5)):
        shard(g, x, z + 2, 3, 3, 7, lean=(0, -1), role="leaf", q=1, lit=False)
    g.paint(g.exposed_top() & g.is_any("stone", "rock") & (g.Y > 60), "grass")
