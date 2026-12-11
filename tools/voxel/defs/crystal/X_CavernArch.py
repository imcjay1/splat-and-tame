"""Cavern arch: a massif of banded rock with a lancet opening, icicles hanging from the roof of the opening and crystals
growing on top. About 24 x 22 x 14 studs, opening 14 studs wide. Variants A ice crystals, B lilac crystals with a wider cut.
Front is -Z; walk through along Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_CavernArch", "category": "cliff", "tags": ["cliff", "crystal", "solid", "gate"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (48, 48, 28), "budget": 3500,
    "variants": {"A": {"half": 14, "roles": ["leaf", "leaf_alt"]}, "B": {"half": 16, "roles": ["leaf_alt", "leaf"]}},
}


def build(g, ctx):
    W, H, D = g.shape
    half, ro = ctx.params["half"], ctx.params["roles"]
    g.chamfer_box(0, 0, 0, W, 34, D, "rock", corner=5)
    g.chamfer_box(6, 34, 3, W - 6, 40, D - 3, "rock", corner=4)
    cx = W // 2
    top = 0
    for y in range(0, 36):
        h = half if y < 20 else max(0, half - (y - 20) * 1)
        if h > 0:
            g.box(cx - h, y, 0, cx + h, y + 1, D, None)
            top = y
    g.strata([(3, "rock.shade"), (14, "rock"), (26, "stone"), (99, "rock")], wobble=1, scale=5, under=("rock",))
    g.paint(g.solid & (g.Y < 2), "rock.shade")
    rng = ctx.rng
    for x in range(cx - 8, cx + 9, 4):
        h = half if True else 0
        ceil = 20 + (half - abs(x - cx)) if abs(x - cx) < half else 20
        for z in (4, 12, 20):
            yc = int(ceil) if False else 20 + max(0, half - abs(x - cx))
            yc = min(yc, 35)
            icicle(g, x, z + int(rng.integers(-1, 2)), yc - 1, 3, int(rng.integers(4, 9)), role=ro[0])
    g.grass_cap("grass", depth=2, drip=3, drip_chance=0.5, light_chance=0.2, under=("rock", "stone", "rock.shade"))
    shard(g, 14, 14, 40, 5, 14, lean=(-2, 0), role=ro[0], q=1)
    shard(g, 24, 16, 40, 6, 17, lean=(0, 1), role=ro[1], q=2)
    shard(g, 33, 12, 40, 4, 11, lean=(2, -1), role=ro[0], q=1)
