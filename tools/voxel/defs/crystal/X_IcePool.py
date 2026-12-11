"""Ice pool: a sunken pool of cyan Glass water in ice-blue banks, for lagoons and lakes. Three tiles share one build: Centre (water to
all four edges), Edge (bank on the -Z side) and Corner (banks on -Z and -X). 16 studs square, flush with the 4-stud ground tile.
Variants A and B differ in the ragged shelf. Tiles abut X_Ground_* tiles and each other without a seam."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "terrain"))
from _helpers_terrain import dilate, pool_mask  # noqa: E402

_ISL = ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"]
META = {
    "name": "X_IcePool", "category": "tile", "tags": ["terrain", "water", "tileable", "crystal"], "island": "crystal",
    "islands": _ISL, "size": (32, 8, 32), "ground_y": 8, "closed": ["+x", "-x", "+z", "-z"], "preview_tile": (3, 3),
    "budget": 600,
    "variants": {"CentreA": {"kind": "centre", "var": "A"}, "CentreB": {"kind": "centre", "var": "B"},
                 "EdgeA": {"kind": "edge", "var": "A"}, "EdgeB": {"kind": "edge", "var": "B"},
                 "CornerA": {"kind": "corner", "var": "A"}, "CornerB": {"kind": "corner", "var": "B"}},
}


def build(g, ctx):
    import numpy as np
    T = g.W
    kind, var = ctx.params["kind"], ctx.params["var"]
    Y = g.Y
    m = pool_mask(kind, T, var)
    ring1 = dilate(m, 2) & ~m
    ring2 = dilate(m, 4) & ~dilate(m, 2)
    if var == "B":
        r = ((np.arange(T)[:, None] // 3 * 7 + np.arange(T)[None, :] // 3 * 13 + g.seed) % 10) < 4
        ring2 = ring2 & ~(r & ~dilate(m, 3))
    top = np.full((T, T), 8, int)
    top[ring2] = 6
    top[ring1] = 4
    top[m] = 3
    g.fill(Y < top[:, None, :], "ice")
    g.fill((Y < top[:, None, :]) & (Y >= top[:, None, :] - 2) & (top[:, None, :] == 8), "snow")
    for lvl, role in ((6, "ice.light"), (4, "ice"), (3, "ice.shade")):
        g.fill((top == lvl)[:, None, :] & (Y < lvl) & (Y >= lvl - 2), role)
    bank = dilate(ring2 | ring1 | m, 1) & (top == 8)
    g.fill(bank[:, None, :] & (Y >= 6) & (Y < 8), "ice.light")
    g.fill(dilate(m, 2)[:, None, :] & (Y >= top[:, None, :]) & (Y < 5), "water")
    g.speckle(g.is_("ice.light"), "snow", 0.2, seed=2)
    g.speckle(g.is_("ice.shade"), "ice", 0.15, seed=3)
