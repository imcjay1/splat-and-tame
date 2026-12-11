"""O_Lantern_Post_A / _B: lamp posts with a Neon lantern core (2 studs, accent only). A = timber post and roofed
lantern on a stone footing; B = iron lamppost with a curved arm and a hanging lantern. Anchor = bottom centre."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _helpers_structures import *  # noqa: E402,F401,F403

META = {
    "name": "O_Lantern_Post",
    "category": "prop",
    "tags": ["lamp", "decor", "solid"],
    "island": "meadow",
    "islands": ["meadow", "candy", "crystal", "storm"],
    "size": lambda p, tile: (6, 18, 6) if p["variant"] == "A" else (10, 20, 6),
    "budget": 300,
    "variants": {"A": {}, "B": {}},
}


def build(g, ctx):
    if ctx.params["variant"] == "A":
        g.chamfer_box(0, 0, 0, 6, 2, 6, "stone", corner=1)
        g.box(2, 2, 2, 4, 10, 4, "wood")
        g.box(1, 3, 1, 5, 4, 5, "bark")                                      # collar
        g.box(1, 10, 1, 5, 11, 5, "bark")                                    # lantern tray
        g.box(1, 11, 1, 5, 15, 5, "glow")
        for cx in (1, 4):
            for cz in (1, 4):
                g.box(cx, 11, cz, cx + 1, 15, cz + 1, "bark")                # corner frame bars
        g.chamfer_box(0, 15, 0, 6, 16, 6, "roof", corner=1)
        g.chamfer_box(1, 16, 1, 5, 17, 5, "roof.light", corner=1)
        g.box(2, 17, 2, 4, 18, 4, "gold")
        ashlar(g, g.is_("stone"), course=1, lens=(2, 3), seed=1, joint_chance=0.3)
        boards_x(g, g.is_("wood"), width=1, seed=2, grain=0.0)
        g.paint(g.is_("roof") & (g.X % 2 == 0), "roof.shade")
    else:
        g.chamfer_box(0, 0, 1, 6, 2, 7, "stone", corner=1)
        ashlar(g, g.is_("stone"), course=1, lens=(2, 3), seed=2, joint_chance=0.3)
        g.box(2, 2, 3, 4, 17, 5, "metal")                                    # iron post
        g.box(1, 2, 2, 5, 4, 6, "metal")
        g.box(1, 5, 2, 5, 6, 6, "metal.shade")
        g.box(2, 17, 3, 4, 19, 5, "metal")
        for i in range(5):                                                   # arm curls out to +X and drops
            g.box(4 + i, 18 - (1 if i == 4 else 0), 3, 5 + i, 20 - (1 if i == 4 else 0), 5, "metal")
        g.box(8, 14, 3, 9, 19, 5, "metal")
        lantern(g, 7, 10, 3, size=2)
        g.box(8, 13, 3, 9, 14, 5, "metal")
        g.paint(g.is_("metal") & (g.Y % 3 == 0) & (g.Y > 6) & (g.Y < 17), "metal.shade")
