"""Puddle: a shallow Glass puddle in a rim of wet mud with rain ripples. About 12 x 12 studs and 1 stud deep, meant to
sit on a ground tile. Variants A round, B long, C two joined. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_Puddle", "category": "prop", "tags": ["storm", "decor", "water"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (24, 4, 24), "budget": 1000,
    "variants": {"A": {"kind": "round"}, "B": {"kind": "long"}, "C": {"kind": "double"}},
}


def build(g, ctx):
    W, H, D = g.shape
    k = ctx.params["kind"]
    xs = np.arange(W)[:, None] + 0.5 - 12
    zs = np.arange(D)[None, :] + 0.5 - 12
    n = noise.value2d(W, D, 5.0, g.seed + 3)
    if k == "round":
        d = np.hypot(xs, zs) / 10.0
    elif k == "long":
        d = np.hypot(xs / 11.5, zs / 6.0)
    else:
        d = np.minimum(np.hypot((xs + 5) / 7.0, (zs + 3) / 6.5), np.hypot((xs - 6) / 6.0, (zs - 5) / 5.5))
    wet = (d + (n - 0.5) * 0.35) < 1.0
    rim = (d + (n - 0.5) * 0.35) < 1.18
    for x in range(W):
        for z in range(D):
            if rim[x, z]:
                g.box(x, 0, z, x + 1, 1, z + 1, "soil.shade" if wet[x, z] else "soil")
            if wet[x, z]:
                g.box(x, 1, z, x + 1, 2, z + 1, "water")
    cx, cz = (12, 12) if k != "double" else (7, 9)
    for r in (3, 6):
        for x in range(W):
            for z in range(D):
                if wet[x, z] and abs(np.hypot(x + 0.5 - cx, z + 0.5 - cz) - r) < 0.55 and (x + z) % 2 == 0:
                    g.box(x, 1, z, x + 1, 2, z + 1, "trim")
