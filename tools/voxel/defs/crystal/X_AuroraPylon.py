"""Aurora pylon: a tall faceted stone-and-ice obelisk with three floating octagon rings, orbiting crystals and a gem
crown with a glowing core and ring (one Neon part, used sparingly). About 18 x 42 x 18 studs. Variants A ice, B lilac, C mixed.
Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "X_AuroraPylon", "category": "prop", "tags": ["exempt-span", "prop", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (36, 88, 36), "budget": 4500,
    "variants": {"A": {"roles": ["ice", "leaf"]}, "B": {"roles": ["leaf_alt", "leaf_alt"]}, "C": {"roles": ["leaf", "leaf_alt"]}},
}


def ring(g, cx, y, cz, ro, ri, role):
    for i in range(3):
        g.chamfer_box(cx - ro, y + i, cz - ro, cx + ro, y + i + 1, cz + ro, role, corner=ro // 2)
        g.box(cx - ri, y + i, cz - ri, cx + ri, y + i + 1, cz + ri, None)


def build(g, ctx):
    r = ctx.params["roles"]
    cx = cz = 18
    g.chamfer_box(4, 0, 4, 32, 3, 32, "rock", corner=4)
    g.chamfer_box(8, 3, 8, 28, 6, 28, "stone", corner=3)
    facet_shard(g, cx, cz, 6, 11, 11, 56, r[0], lean=(0, 0), slant=1, tipn=3, tip="stone.light", q=3)
    for y in (12, 22, 32, 42):
        g.chamfer_box(cx - 7, y, cz - 7, cx + 7, y + 2, cz + 7, "stone.light", corner=2)
    ring(g, cx, 52, cz, 14, 11, r[1]); ring(g, cx, 62, cz, 11, 8, r[0]); ring(g, cx, 71, cz, 8, 5, r[1])
    for (x, z, y, h) in ((4, 14, 44, 9), (32, 22, 56, 10), (6, 26, 66, 8)):
        facet_shard(g, x, z, y, 4, 4, h, r[(x // 4) % 2], lean=(0, 0), slant=1 if x > 10 else -1)
    diamond(g, cx, 78, cz, 5, 8, 5, r[0], tip="trim", ry_down=5, q=1)
    g.box(cx - 1, 84, cz - 1, cx + 1, 87, cz + 1, "glow")
    for y in range(14, 46):
        if y % 3 != 2:
            g.set(cx, y, cz - 6 + (0 if y < 30 else 0) - 0, "glow") if False else None
    for y in range(14, 46, 2):
        zz = np.where(g.solid[cx, y, :])[0]
        if len(zz):
            g.set(cx, y, int(zz.min()), "glow")
    edge_hi(g, ("stone",), "stone.light")
