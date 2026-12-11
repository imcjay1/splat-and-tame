"""Ruined slate tower: a square brick tower with a jagged broken crown, an arched window, a half-floor, moss and fallen
blocks at its foot. About 14 x 22 x 14 studs. Variants A tall, B half collapsed, C with a lightning rod and glow crack. Front is -Z.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_RuinTower", "category": "building", "tags": ["building", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (44, 52, 44), "budget": 5000,
    "variants": {"A": {"drop": 6, "rod": False}, "B": {"drop": 20, "rod": False}, "C": {"drop": 10, "rod": True}},
}


def build(g, ctx):
    p = ctx.params; rng = ctx.rng
    ox = 8; S_ = 28; t = 5
    g.chamfer_box(ox - 3, 0, ox - 3, ox + S_ + 3, 3, ox + S_ + 3, "rock", corner=3)
    H0 = 46
    for x in range(S_):
        for z in range(S_):
            if min(x, z, S_ - 1 - x, S_ - 1 - z) >= t:
                continue
            jag = int(rng.integers(0, 5)) * 2 + (p["drop"] if (x + z > S_ and p["drop"] > 12) else 0) + (x // 7) % 2 * 3
            h = H0 - jag
            g.box(ox + x, 3, ox + z, ox + x + 1, h, ox + z + 1, "stone")
    g.paint(g.is_("stone") & (g.Y >= 3) & (g.Y % 6 == 0), "rock")
    g.paint(g.is_("stone") & (g.Y >= 3) & (g.Y % 6 == 3), "stone.light")
    g.box(ox + t, 3, ox + t, ox + S_ - t, 4, ox + S_ - t, "rock.shade")
    g.box(ox + t, 24, ox + t, ox + S_ - t, 26, ox + S_ - 12, "wood"); g.planks(g.is_("wood"), ("wood", "wood.light", "wood.shade"), width=2, axis="x")
    # arched window and door arch on the front wall
    g.box(ox + 10, 14, ox, ox + 18, 30, ox + t, None); g.box(ox + 11, 30, ox, ox + 17, 33, ox + t, None); g.box(ox + 12, 33, ox, ox + 16, 35, ox + t, None)
    g.box(ox + 9, 14, ox - 1, ox + 10, 31, ox + 1, "stone.light"); g.box(ox + 18, 14, ox - 1, ox + 19, 31, ox + 1, "stone.light")
    g.box(ox + 10, 3, ox, ox + 18, 12, ox + t, None); g.box(ox + 11, 12, ox, ox + 17, 14, ox + t, None)
    # fallen blocks
    for (x, z, s) in ((2, 38, 6), (34, 36, 7), (38, 6, 5), (36, 24, 4)):
        g.chamfer_box(x, 3, z, x + s, 3 + s - 1, z + s, "stone", corner=1)
    if p["rod"]:
        pole(g, ox + 4, ox + 4, 30, 50, w=2); g.box(ox + 4, 50, ox + 4, ox + 6, 52, ox + 6, "glow")
        bolt(g, ox + 14, 38, ox - 1, 20, seed=4)
    g.strata([(3, "rock.shade")], wobble=0, scale=6, under=("rock",))
    g.grass_cap("grass", depth=1, drip=0, under=("rock", "stone"))
    edge_hi(g, ("grass",), "grass.light")
