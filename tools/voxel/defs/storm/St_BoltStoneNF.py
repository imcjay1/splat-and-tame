"""Neon-free variant (teal accent2 instead of Neon glow): Bolt stone: a big slate boulder split by a lightning strike, with a Neon crack, scorched ground and fused glints.
About 14 x 11 x 13 studs. Variants A one crack, B two cracks and a broken half, C cracked with shards flung out.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_BoltStoneNF", "category": "rock", "tags": ["rock", "storm", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (28, 22, 26), "budget": 2000,
    "variants": {"A": {"cracks": 1, "split": False}, "B": {"cracks": 2, "split": True}, "C": {"cracks": 1, "split": False, "debris": True}},
}


def build(g, ctx):
    p = ctx.params
    rock = np.zeros(g.shape, bool)
    rock |= g.ellipsoid(14, 1.0, 13, 12, 11.5, 10.5, None, wobble=0.12, wobble_scale=4.0)
    rock |= g.ellipsoid(6, 0.0, 19, 4.5, 6.5, 4.0, None, wobble=0.15, wobble_scale=3.0, seed=g.seed + 7)
    g.fill(rock, "rock")
    if p["split"]:
        g.box(13, 0, 0, 16, 22, 26, None)
        g.box(16, 0, 0, 28, 22, 26, None) if False else None
    g.strata([(3, "rock.shade"), (9, "rock"), (99, "stone")], wobble=1, scale=5, under=("rock",))
    # strike crack: a jagged Neon line down the front face and over the top
    rng = ctx.rng
    for c in range(p["cracks"]):
        x = 10 + c * 8 + int(rng.integers(-1, 2))
        for y in range(19, 3, -1):
            x += int(rng.integers(-1, 2)) if y % 3 == 0 else 0
            z = 0
            while z < g.D and not g.solid[x, y, z]:
                z += 1
            if z < g.D and (y % 4 != 0):
                g.set(x, y, z, "accent2")
    g.paint(g.exposed_top() & g.is_any("stone") & (g.Y > 12), "stone.light")
    g.grass_cap("grass", depth=1, drip=1, drip_chance=0.3, under=("stone",))
    if p.get("debris"):
        for (x, z) in ((2, 3), (24, 4), (25, 16)):
            g.box(x, 0, z, x + 3, 2, z + 3, "rock"); g.box(x, 2, z, x + 2, 3, z + 2, "stone")
    edge_hi(g, ("stone", "rock"), "stone.light")
