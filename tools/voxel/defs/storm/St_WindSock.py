"""Wind sock: a pole on a slate footing carrying a striped cone that streams in the wind, the sign of Squall Landing.
About 12 x 22 studs. Variants A yellow and white, B teal and white, C two socks on one pole. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _storm_helpers import *  # noqa: E402,F403

META = {
    "name": "St_WindSock", "category": "prop", "tags": ["storm", "decor", "solid"], "island": "storm",
    "islands": ["storm_a", "storm_ab", "storm_b", "storm_bb", "storm_c", "storm_cb", "storm_d", "storm_db", "storm_e", "storm_eb"], "size": (28, 44, 12), "budget": 1000,
    "variants": {"A": {"cols": ("accent", "snow"), "n": 1}, "B": {"cols": ("leaf", "snow"), "n": 1}, "C": {"cols": ("accent", "leaf"), "n": 2}},
}


def sock(g, x0, y, z, cols, ln=18, w0=7):
    for i in range(ln):
        w_ = max(2, int(round(w0 - (w0 - 2) * i / ln)))
        yy = y - (i // 8)
        lay(g, x0 + i, yy - w_ // 2, z - w_ // 2, x0 + i + 1, yy - w_ // 2 + w_ if False else yy - w_ // 2 + 1, cols[(i // 3) % 2], 0) if False else None
        g.chamfer_box(x0 + i, yy - w_ // 2, z - w_ // 2, x0 + i + 1, yy - w_ // 2 + w_, z - w_ // 2 + w_, cols[(i // 3) % 2], corner=1 if w_ > 3 else 0)


def build(g, ctx):
    p = ctx.params
    plinth(g, 5, 6, 3.5, 4, 3, "rock", seed=1)
    pole(g, 5, 6, 3, 40, w=2, rings=(12,), ring_role="gold")
    g.box(4, 40, 5, 6, 42, 7, "gold")
    g.box(5, 36, 5, 8, 38, 7, "metal")
    sock(g, 8, 38, 6, p["cols"])
    if p["n"] == 2:
        g.box(5, 26, 5, 8, 28, 7, "metal")
        sock(g, 8, 27, 6, p["cols"][::-1], ln=14, w0=5)
    g.grass_cap("grass", depth=1, drip=0, under=("rock",))
