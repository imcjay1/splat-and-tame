"""Crash-site debris (multi-piece set): a scorched scatter plinth with broken crates and barrels, plank piles, a snapped tail fin,
an upright propeller blade and one smouldering ember (the only Neon). About 32 x 12 x 24 studs. Variants A, B, C rearrange it.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_CrashDebris", "category": "prop", "tags": ["prop", "storm", "solid", "landmark"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (64, 26, 48), "budget": 3500,
    "variants": {"A": {"s": 1}, "B": {"s": 2}, "C": {"s": 3}},
}


def build(g, ctx):
    rng = np.random.default_rng(ctx.params["s"] * 5)
    g.chamfer_box(2, 0, 2, 62, 3, 46, "rock", corner=10)
    g.chamfer_box(6, 3, 6, 58, 4, 42, "scorch", corner=8)
    spots = [(10, 10), (30, 8), (46, 14), (14, 28), (38, 30), (22, 18)]
    rng.shuffle(spots)
    for (x, z) in spots[:3]:                                                    # crates
        s = int(rng.integers(6, 10))
        g.box(x, 4, z, x + s, 4 + s, z + s, "wood"); g.planks(g.is_("wood") & (g.X >= x) & (g.X < x + s), ("wood", "wood.light", "wood.shade"), width=1, axis="y", seed=x)
        g.box(x, 4 + s - 1, z, x + s, 4 + s, z + s, "metal")
    x, z = spots[3]
    g.chamfer_box(x, 4, z, x + 7, 14, z + 7, "wood", corner=2); g.box(x, 7, z, x + 7, 8, z + 7, "metal"); g.box(x, 11, z, x + 7, 12, z + 7, "metal")
    x, z = spots[4]
    for i in range(4):
        g.box(x, 4 + i, z + i, x + 14, 5 + i, z + i + 3, "wood" if i % 2 else "wood.light")
    x, z = spots[5]
    for t in range(14):                                                         # snapped tail fin
        g.box(x + t, 4, z, x + t + 1, 5 + (14 - t) // 2 + 6, z + 2, "accent" if t % 5 else "accent.shade")
    pole(g, 52, 34, 4, 22, w=2, role="metal")
    g.box(46, 18, 33, 58, 21, 36, "metal.light"); g.box(56, 18, 33, 58, 21, 36, "accent")
    g.box(30, 4, 36, 33, 6, 39, "glow")
