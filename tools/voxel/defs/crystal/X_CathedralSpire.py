"""Crystal cathedral spire hero: a stone nave with a pointed doorway and lancet windows, four leaning turret crystals,
flying buttresses and a tall faceted central spire with one glowing core slit (a single Neon part). About 28 x 40 x 28 studs.
Variants A ice, B lilac, C mixed. Front is -Z. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _crystal_helpers import *  # noqa: E402,F403

# exempt-span: hero set-piece, S-tier detail needed at eye level
META = {
    "name": "X_CathedralSpire", "category": "building", "tags": ["exempt-span", "building", "crystal", "solid", "landmark"], "island": "crystal",
    "islands": ["crystal_a", "crystal_ab", "crystal_b", "crystal_bb", "crystal_c", "crystal_cb", "crystal_d", "crystal_db", "crystal_e", "crystal_eb"], "size": (56, 84, 56), "budget": 6500,
    "variants": {"A": {"roles": ["leaf", "leaf_alt"]}, "B": {"roles": ["leaf_alt", "leaf"]}, "C": {"roles": ["leaf", "leaf"]}},
}


def build(g, ctx):
    r = ctx.params["roles"]
    g.chamfer_box(2, 0, 4, 54, 4, 52, "rock", corner=4)
    g.chamfer_box(8, 4, 14, 48, 24, 44, "stone", corner=2)
    g.paint(g.is_("stone") & (g.Y % 6 == 0), "stone.shade")
    g.paint(g.is_("stone") & (g.Y % 6 == 3), "stone.light")
    g.box(22, 4, 14, 34, 16, 19, None); g.box(24, 16, 14, 32, 19, 19, None); g.box(26, 19, 14, 30, 21, 19, None)
    g.box(21, 4, 13, 22, 17, 15, "stone.light"); g.box(34, 4, 13, 35, 17, 15, "stone.light")
    for x in (12, 40):
        for y in (10,):
            g.box(x, y, 13, x + 3, y + 8, 15, "window"); g.box(x + 1, y + 8, 13, x + 2, y + 10, 15, "window")
    facet_shard(g, 28, 30, 20, 16, 14, 62, r[0], lean=(0, 0), slant=1, core=True)
    for i, (x, z, ln) in enumerate(((11, 17, (4, 2)), (45, 17, (-4, 2)), (11, 41, (4, -2)), (45, 41, (-4, -2)))):
        facet_shard(g, x, z, 20, 7, 7, 30, r[(i + 1) % 2], lean=ln, slant=1 if i % 2 else -1)
    for (x0, dx) in ((15, 1), (41, -1)):             # flying buttresses toward the spire
        for t in range(10):
            g.box(x0 + dx * t, 38 - t // 2 * 0 + t // 3, 28, x0 + dx * t + 1 + (0 if dx > 0 else 0), 40 + t // 3, 32, "stone.light")
    g.paint(g.exposed_top() & g.is_any("stone", "stone.light"), "snow")
    edge_hi(g, ("stone",), "stone.light")
    rock_skin(g)
