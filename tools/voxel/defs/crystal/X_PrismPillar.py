"""Prism pillar: a banded octagonal column on a stepped plinth with a flared capital and a glowing gem on top, for ice
bridges and lantern caves. Variants A 32 studs tall, B 22 studs, C lilac 28 studs. 8 studs wide. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

META = {
    "name": "X_PrismPillar", "category": "prop", "tags": ["crystal", "landmark", "solid"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": lambda p, t: (16, p["h"], 16), "budget": 1500,
    "variants": {"A": {"h": 72, "role": "leaf"}, "B": {"h": 52, "role": "leaf"}, "C": {"h": 64, "role": "leaf_alt"}},
}


def build(g, ctx):
    W, H, D = g.shape
    role = ctx.params["role"]
    light, mid, shade = ramp(role)
    c = 8
    g.chamfer_box(0, 0, 0, 16, 2, 16, "rock", corner=3)
    g.chamfer_box(1, 2, 1, 15, 4, 15, "rock", corner=3)
    top = H - 16
    for y in range(4, top):
        band = (y - 4) % 12
        w_ = 5 if band not in (10, 11) else 6
        r = light if band < 4 else (mid if band < 10 else shade)
        g.chamfer_box(c - w_, y, c - w_, c + w_, y + 1, c + w_, r, corner=2)
    g.paint((g.X == c - 5) & (g.Z == c - 5) & g.solid, light)
    g.chamfer_box(c - 7, top, c - 7, c + 7, top + 2, c + 7, "stone", corner=3)
    g.chamfer_box(c - 6, top + 2, c - 6, c + 6, top + 4, c + 6, "stone.light", corner=2)
    diamond(g, c, top + 9, c, 5, 6, 5, role, tip="trim", ry_down=5, q=1)
    g.box(c - 1, top + 6, c - 1, c + 1, top + 11, c + 1, "glow")
    g.paint(g.is_("stone") & (g.Y < 4), "stone.shade")
