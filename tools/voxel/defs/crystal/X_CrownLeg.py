"""Leg under the Glass Crown summit: a massive crystal-rock pillar that carries the plaza, wide stone capital at the top
narrowing downward to a faceted point, ringed by down-pointing crystals. About 20 x 45 x 20 studs; place with its top
touching the plaza underside. Variants A ice, B lilac, C forked. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "X_CrownLeg", "category": "cliff", "tags": ["exempt-span", "cliff", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (44, 92, 44), "budget": 4500,
    "variants": {"A": {"role": "leaf", "fork": False}, "B": {"role": "leaf_alt", "fork": False}, "C": {"role": "leaf", "fork": True}},
}


def build(g, ctx):
    p = ctx.params; rr = p["role"]
    l, m, s = ramp(rr)
    cx = cz = 22
    H = 92
    g.chamfer_box(2, H - 8, 2, 42, H, 42, "rock", corner=8)
    g.chamfer_box(5, H - 14, 5, 39, H - 8, 39, "stone", corner=6)
    for y in range(6, H - 14):
        u = (y - 6) / (H - 20)
        w_ = max(2, int(round(3 + 14 * (u ** 0.75))))
        tone = s if y < 12 else (m if (y // 8) % 2 else l)
        cut = max(0, w_ // 3)
        offx = 0
        if p["fork"] and y > 30:
            for sx in (-1, 1):
                ww = max(2, w_ // 2 + 2)
                x0 = cx + sx * (4 + (y - 30) // 4) - ww // 2
                lay(g, x0, y, cz - ww // 2, x0 + ww, cz + ww // 2 + 1, tone, 0)
        else:
            lay(g, cx - w_, y, cz - w_, cx + w_, cz + w_, tone, cut)
        if not p["fork"] or y <= 30:
            g.box(cx - w_ + cut, y, cz - w_, cx - 1, y + 1, cz - w_ + 1, l)
            g.box(cx + w_ - 1, y, cz - w_ + cut, cx + w_, y + 1, cz + w_ - cut, s)
    rng = ctx.rng
    for i in range(8):
        a = 6.2832 * i / 8 + 0.3
        y0 = 40 + int(rng.integers(0, 24))
        ww = 6 + int(rng.integers(0, 3))
        x, z = cx + int(round(np.cos(a) * 13)), cz + int(round(np.sin(a) * 13))
        facet_shard(g, x, z, y0, 5, 5, 14, rr if i % 2 else "leaf_alt", lean=(np.cos(a) * 4, np.sin(a) * 4), slant=1 if i % 2 else -1)
    g.paint(g.exposed_top() & g.is_("rock"), "snow")
    glow_dots(g, g.exposed_side() & g.is_any(rr, rr + ".light") & (g.Y > 30), 2, seed=1)
