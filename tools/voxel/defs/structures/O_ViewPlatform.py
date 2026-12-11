"""O_ViewPlatform_A / B: viewpoint platform for island edges, 12 x 12 studs, deck top 2 studs up (level with the tile
tops) so it sits flush at an edge and overhangs. Railings on three sides, an open front (-Z) with a 6 stud gap and two entry
steps, a coin telescope and a bench. A = timber deck on corner stilts with cross-bracing, B = stone terrace with a
balustrade. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_ViewPlatform",
    "category": "prop",
    "tags": ["platform", "walkable", "viewpoint"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": (28, 22, 28),
    "budget": 3200,
    "variants": {"A": {}, "B": {}},
    "ground_y": 4,
}


def build(g, ctx):
    W, Hh, D = g.shape
    B = ctx.params["variant"] == "B"
    DK = 4
    if B:
        g.chamfer_box(0, 0, 0, W, DK, D, "stone", corner=1)
        ashlar(g, g.is_("stone"), course=2, lens=(5, 7, 4), seed=3, joint_chance=0.5)
        g.paint(g.is_("stone") & (g.Y == DK - 1), "stone.light")
        g.paint(g.is_("stone") & (g.Y == DK - 1) & (((g.X // 4) + (g.Z // 4)) % 2 == 0), "path.light")
        g.paint(g.is_("stone") & (g.Y < 1), "stone.shade")
    else:
        g.box(0, 2, 0, W, DK, D, "wood")
        boards_x(g, g.is_("wood") & (g.Y >= 2), width=2, seed=4, grain=0.05)
        g.paint(g.is_("wood") & (g.Y == 2), "wood.shade")
        for (x, z) in ((1, 1), (W - 5, 1), (1, D - 5), (W - 5, D - 5)):
            g.box(x, 0, z, x + 4, 2, z + 4, "bark")                                   # stub stilts
        for z in (1, D - 3):
            g.box(0, 0, z, W, 1, z + 2, "bark") if False else None
        # cross braces under the deck edge
        for i in range(8):
            g.box(5 + i, 1, 1, 6 + i, 2, 3, "bark")
            g.box(W - 6 - i, 1, 1, W - 5 - i, 2, 3, "bark")
    top = g.is_any("wood", "stone", "stone.light")
    # railings: posts every 8, rails; open front gap x 11..17 (6 studs: 12 voxels -> 8..20)
    gap = (8, 20)
    def rail(x0, z0, x1, z1):
        g.box(x0, DK + 4, z0, x1, DK + 6, z1, "wood.light" if not B else "stone.light")
        g.box(x0, DK + 1, z0, x1, DK + 2, z1, "wood" if not B else "stone") if not B else g.box(x0, DK, z0, x1, DK + 2, z1, "stone")
    def post_(x, z):
        role = "wood" if not B else "stone"
        g.box(x, DK, z, x + 2, DK + 7, z + 2, role)
        g.box(x, DK + 7, z, x + 2, DK + 8, z + 2, "wood.light" if not B else "stone.light")
    for a in range(0, W - 1, 6):
        post_(a if a < W - 2 else W - 2, D - 2)
        post_(a if a < W - 2 else W - 2, 0) if (a < gap[0] or a >= gap[1]) else None
    post_(W - 2, D - 2); post_(W - 2, 0)
    for a in range(0, D - 1, 6):
        post_(0, a); post_(W - 2, a)
    post_(0, 0)
    rail(0, D - 2, W, D)
    rail(0, 0, 2, D)
    rail(W - 2, 0, W, D)
    rail(0, 0, gap[0] + 2, 2)
    rail(gap[1] - 2, 0, W, 2)
    if B:
        for a in range(2, W - 2, 3):
            g.box(a, DK + 2, D - 2, a + 1, DK + 4, D - 1, "stone")
    # entry steps at the front
    g.box(gap[0] + 2, 0, -0 if False else 0, gap[1] - 2, 2, 2, "stone") if False else None
    # telescope on the back rail side and a bench
    g.box(20, DK, 20, 22, DK + 8, 22, "metal")
    for i in range(6):
        g.box(19 - 0, DK + 7 + i // 3, 18 - i, 21, DK + 9 + i // 3, 19 - i + 0, "gold") if False else None
    g.box(19, DK + 8, 17, 23, DK + 11, 21, "gold")
    g.box(19, DK + 9, 15, 23, DK + 11, 17, "metal")
    g.box(20, DK + 9, 14, 22, DK + 10, 15, "window")
    g.box(4, DK, 12, 7, DK + 3, 18, "bark")
    g.box(3, DK + 3, 11, 8, DK + 4, 19, "wood.light")
    # lantern on the corner posts, flag
    lantern(g, 0, DK + 8, D - 2, size=2)
    lantern(g, W - 2, DK + 8, D - 2, size=2)
    g.box(W - 1, DK + 8, 0, W, DK + 20, 1, "bark") if False else None
    # flowers in a planter by the bench
    g.box(4, DK, 4, 9, DK + 2, 8, "wood")
    g.box(5, DK + 2, 5, 8, DK + 3, 7, "leaf")
    g.set(5, DK + 3, 5, "flower_a"); g.set(7, DK + 3, 6, "flower_b")
