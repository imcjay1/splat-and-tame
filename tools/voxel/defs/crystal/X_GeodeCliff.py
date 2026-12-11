"""Geode cliff: a banded rock wall with frost on top and crystal-filled pockets opened in its face (front is -Z).
About 16 x 12 x 6 studs. Variants A two pockets, B one big lilac pocket, C three small pockets. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_GeodeCliff", "category": "cliff", "tags": ["cliff", "crystal", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (32, 28, 12), "budget": 2500,
    "variants": {"A": {"pockets": [(8, 6, 7, 9), (23, 10, 6, 8)], "role": "leaf"},
                 "B": {"pockets": [(15, 5, 12, 14)], "role": "leaf_alt"},
                 "C": {"pockets": [(6, 4, 5, 6), (16, 11, 5, 7), (26, 5, 5, 6)], "role": "leaf"}},
}


def build(g, ctx):
    W, H, D = g.shape
    # wall: ragged top, 2-voxel steps in depth on the front face
    n = noise.value2d(W, 1, 5.0, g.seed + 5)[:, 0]
    for x in range(W):
        top = 21 + int(round(n[x] * 3.0)) * 2 // 2
        front = 1 + (int(n[(x * 5) % W] * 3) % 2)
        g.box(x, 0, front, x + 1, top, D, "rock")
    g.strata([(3, "rock.shade"), (9, "rock"), (15, "stone"), (99, "rock")], wobble=1, scale=5, under=("rock",))
    g.grass_cap("grass", depth=2, drip=3, drip_chance=0.5, light_chance=0.2, under=("rock", "stone", "rock.shade"))
    role = ctx.params["role"]
    for (px, py, pw, ph) in ctx.params["pockets"]:
        g.box(px, py, 0, px + pw, py + ph, 5, None)
        g.box(px - 1, py - 1, 1, px + pw + 1, py, 6, "stone.light")
        g.box(px - 1, py + ph, 1, px + pw + 1, py + ph + 1, 6, "stone.light")
        g.box(px - 1, py, 1, px, py + ph, 6, "stone.light")
        g.box(px + pw, py, 1, px + pw + 1, py + ph, 6, "stone.light")
        g.box(px, py, 4, px + pw, py + ph, 6, "wood")
        for j, (dx, hh) in enumerate(((1, ph - 2), (pw // 2, ph - 1), (pw - 2, ph - 3))):
            if pw >= 5 or j != 1:
                shard(g, px + dx, 3, py, 2 if pw < 8 else 3, hh, lean=((dx - pw / 2) * 0.5, 0), role=role if j != 1 else ("leaf" if role == "leaf_alt" else "leaf_alt"), q=1, lit=False, tip="trim")
        g.set(px + pw // 2, py + 1, 4, "glow")
